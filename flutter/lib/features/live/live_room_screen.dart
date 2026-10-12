import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config/supabase_config.dart';
import '../../core/theme/app_colors.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_host_repository.dart';
import '../../repositories/live_repository.dart';
import 'comments/comments.dart';
import 'creator/creator_live_room_layout.dart';
import 'live_data.dart';
import 'live_host_provider.dart';
import 'live_reaction_provider.dart';
import 'live_recorder.dart';
import 'live_room_telemetry_provider.dart';
import 'live_stage_provider.dart';
import 'live_voice_service.dart';
import 'widgets/gift_room_event_layer.dart';
import 'widgets/podbean_live_room_layout.dart';
import 'widgets/reaction_fab.dart';

class LiveRoomRouteArgs { const LiveRoomRouteArgs({required this.room, this.isHost=false}); final LiveRoom room; final bool isHost; }
class LiveRoomDeepLinkArgs { const LiveRoomDeepLinkArgs({required this.roomId, this.isHost=false}); final int roomId; final bool isHost; }
class LiveRoomScreen extends ConsumerStatefulWidget { const LiveRoomScreen({super.key,this.room,this.isHost=false,this.roomId}); final LiveRoom? room; final bool isHost; final int? roomId; @override ConsumerState<LiveRoomScreen> createState()=>_LiveRoomScreenState(); }
class _LiveRoomScreenState extends ConsumerState<LiveRoomScreen> {
  LiveRoom? _resolvedRoom; bool _resolving=true; bool _failed=false; bool _joined=false; bool _roomEnded=false; bool _effectiveIsHost=false; Timer? _heartbeat; Timer? _sessionWarningTimer; Timer? _sessionEndTimer; bool _sessionWarningShown=false;
  late final LiveVoiceNotifier _voice; late final LiveRepository _repo;
  LiveRoom? get _room=>widget.room??_resolvedRoom;
  @override void initState(){super.initState();_effectiveIsHost=widget.isHost;_voice=ref.read(liveVoiceProvider.notifier);_repo=ref.read(liveRepositoryProvider);WidgetsBinding.instance.addPostFrameCallback((_)=>_resolveAndEnter());}
  Future<void> _resolveAndEnter() async {
    try {
      var room=widget.room;
      if(room==null&&widget.roomId!=null) room=await _repo.getLiveRoom(widget.roomId!);
      room??=await _repo.getActiveHostedRoom();
      final liveRoom=room;
      if(liveRoom==null||liveRoom.id==0){if(mounted)setState((){_failed=true;_resolving=false;});return;}
      // Ownership is resolved off the render path: a slow or failing lookup
      // must never leave a listener staring at a blank room. Previously this
      // query was awaited before the first frame and any error blanked it.
      if(!_effectiveIsHost){_resolveOwnershipInBackground(liveRoom.id);}
      if(!mounted)return;
      // Render the real room immediately. Joining membership and LiveKit are
      // transport work and must not block the visual room from appearing.
      setState((){_resolvedRoom=liveRoom;_joined=true;_resolving=false;});
      ref.read(liveCommentProvider.notifier).startListening(liveRoom.id);ref.read(liveReactionProvider.notifier).startListening(liveRoom.id);ref.read(liveHostProvider.notifier).startListening(liveRoom.id);ref.read(liveRoomTelemetryProvider.notifier).startListening(liveRoom.id);
      if(_effectiveIsHost){_startHostSession(liveRoom.id);}else{try{await Future.wait([ref.read(liveHostRepositoryProvider).cancelRequestToSpeak(liveRoom.id),_repo.joinRoom(liveRoom.id)]);}catch(e){debugPrint('[live_room] membership join failed: $e');if(mounted)_toast('Could not join the live room. Please try again.');}}
      if(!mounted)return;
      await _connectVoice(liveRoom);
    }catch(e){debugPrint('[live_room] entry failed: $e');if(mounted)setState((){_failed=true;_resolving=false;});}
  }
  /// Re-runs room entry after a failed resolve (the error state's Retry).
  void _retry(){if(!mounted)return;setState((){_failed=false;_resolving=true;});_resolveAndEnter();}
  /// Resolves whether the signed-in user hosts [roomId] **without blocking
  /// the room from rendering**. A failed or denied lookup leaves the safe
  /// listener default in place; a positive match promotes host mode in situ.
  void _resolveOwnershipInBackground(int roomId) {
    final user=ref.read(currentUserProvider);
    if(user?.id==null)return;
    unawaited(() async {
      try {
        final ownerId=await _repo.hostUserId(roomId);
        if(!mounted||ownerId==null||ownerId!=user!.id||_effectiveIsHost)return;
        setState(()=>_effectiveIsHost=true);
        _startHostSession(roomId);
      } catch(e) {
        debugPrint('[live_room] ownership lookup failed (staying a listener): $e');
      }
    }());
  }
  /// Starts the host heartbeat + session timers once (idempotent).
  void _startHostSession(int roomId) {
    if(_heartbeat!=null)return;
    _repo.heartbeatRoom(roomId).catchError((_){});
    _heartbeat=Timer.periodic(const Duration(seconds:30),(_){if(mounted&&!_roomEnded)_repo.heartbeatRoom(roomId).catchError((_){});});
    _startSessionTimers();
  }
  Future<void> _connectVoice(LiveRoom room) async { final user=ref.read(currentUserProvider);if(user==null)return;try{await _voice.connect(room.id,canPublish:_effectiveIsHost,user:user);}catch(e){debugPrint('[live_room] voice connection failed: $e');if(mounted)_toast('Could not connect the live audio session.');} }
  void _startSessionTimers() {
    // Fire at 115 minutes (5 min before 2-hour limit)
    _sessionWarningTimer = Timer(const Duration(minutes: 115), () {
      if (mounted && !_roomEnded) {
        setState(() => _sessionWarningShown = true);
        _toast('5 minutes remaining in this live session');
      }
    });
    // Auto-end at 120 minutes
    _sessionEndTimer = Timer(const Duration(minutes: 120), () {
      if (mounted && !_roomEnded) {
        _toast('Live session has reached the 2-hour limit');
        _handleExitRequest();
      }
    });
  }

  @override void dispose(){_heartbeat?.cancel();_sessionWarningTimer?.cancel();_sessionEndTimer?.cancel();final roomId=_room?.id;WidgetsBinding.instance.addPostFrameCallback((_){try{_voice.disconnect();}catch(_){}try{ref.read(liveCommentProvider.notifier).stopListening();}catch(_){}try{ref.read(liveReactionProvider.notifier).stopListening();}catch(_){}try{ref.read(liveHostProvider.notifier).stopListening();}catch(_){}try{ref.read(liveRoomTelemetryProvider.notifier).stopListening();}catch(_){}if(roomId!=null&&roomId!=0&&!_effectiveIsHost)_repo.leaveRoom(roomId).catchError((_){});});super.dispose();}
  Future<void> _handleExitRequest() async {
    if(!_effectiveIsHost){Navigator.of(context).pop();return;}
    final action=await showModalBottomSheet<String>(context:context,backgroundColor:AppColors.surface,builder:(context)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[const SizedBox(height:8),ListTile(title:const Text('Leave live room',style:TextStyle(color:Colors.white)),subtitle:const Text('The room stays live for listeners',style:TextStyle(color:Colors.white54)),onTap:()=>Navigator.pop(context,'leave')),ListTile(title:const Text('End live room',style:TextStyle(color:AppColors.red)),subtitle:const Text('Ends the session for everyone',style:TextStyle(color:Colors.white54)),onTap:()=>Navigator.pop(context,'end')),ListTile(title:const Text('Cancel',style:TextStyle(color:Colors.white70)),onTap:()=>Navigator.pop(context)),const SizedBox(height:8)])));
    if(!mounted||action==null)return;if(action=='leave'){Navigator.of(context).pop();return;}
    final confirmed=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(backgroundColor:AppColors.surface,title:const Text('End live room?',style:TextStyle(color:Colors.white)),content:const Text('The live room will close for every listener.',style:TextStyle(color:Colors.white70)),actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('End'))]));
    if(!mounted||confirmed!=true)return;_roomEnded=true;_heartbeat?.cancel();if(LiveRecorder.instance.isRecording){final recording=await LiveRecorder.instance.stop();if(recording!=null)await _uploadRecording(recording.bytes,recording.durationSeconds,recording.mimeType);}await ref.read(liveHostProvider.notifier).endLive();if(mounted)Navigator.of(context).pop();
  }
  Future<void> _uploadRecording(List<int> bytes,int duration,String mimeType) async {
    try {
      final client=SupabaseConfig.tryResolveClient();
      if(client==null)throw StateError('Supabase unavailable');
      final roomId=_room?.id??widget.roomId;
      final ext=mimeType.contains('webm')?'webm':mimeType.contains('ogg')?'ogg':mimeType.contains('mp4')?'m4a':'webm';
      final userId=client.auth.currentUser?.id;
      if(userId==null)throw StateError('User not authenticated');
      final storagePath='$userId/${roomId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await client.storage.from('audio').uploadBinary(storagePath,Uint8List.fromList(bytes),fileOptions:const FileOptions(upsert:false,contentType:'audio/webm'));
      final result=await client.functions.invoke('finalize-live-recording',body:{'room_id':roomId,'storage_path':storagePath,'duration':duration,'mime_type':mimeType,'markers':LiveRecorder.instance.markers.map((m)=>m.toJson()).toList(growable:false)});
      debugPrint('[live_room] recording finalization: ${result.data}');
      if(!mounted)return;
      dynamic idValue;
      final data=result.data;
      if(data is Map){idValue=data['episode_id']??data['episodeId']??data['public_id']??data['publicId'];final nested=data['episode'];if(idValue==null&&nested is Map)idValue=nested['PublicId']??nested['publicId'];}
      final episodeId=idValue is num?idValue.toInt():int.tryParse(idValue?.toString()??'');
      if(episodeId!=null&&episodeId>0){await context.push('/live-recording/$episodeId');}else{_toast('Recording saved. Open Creator Studio to finish its metadata.');}
    }catch(e){debugPrint('[live_room] recording finalization failed: $e');if(mounted)_toast('Recording could not be finalized. Please try again from Creator Studio.');}
  }
  @override Widget build(BuildContext context){final room=_room;if(_failed)return Scaffold(backgroundColor:AppColors.background,body:SafeArea(child:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.podcasts_rounded,size:44,color:Colors.white24),const SizedBox(height:16),const Text('This live room is unavailable',textAlign:TextAlign.center,style:TextStyle(color:Colors.white,fontSize:17,fontWeight:FontWeight.w700)),const SizedBox(height:6),const Text('It may have ended, or it could not be loaded right now.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white60,fontSize:13)),const SizedBox(height:20),FilledButton(onPressed:_retry,child:const Text('Try again')),const SizedBox(height:4),TextButton(onPressed:()=>Navigator.of(context).pop(),child:const Text('Go back',style:TextStyle(color:Colors.white70)))])))));if(_resolving||room==null||!_joined)return const Scaffold(backgroundColor:AppColors.background,body:Center(child:CircularProgressIndicator(color:Color(0xFFE63946),strokeWidth:2.5)));
    // Auto-close when host ends room
    if(!_effectiveIsHost){
      ref.listen<AsyncValue<String?>>(liveRoomStatusProvider(room.id),(prev,next){
        if(!mounted)return;
        next.whenData((status){
          if(status=='ended'||status=='ended_by_host'){
            _toast('The host has ended the live room.');
            Navigator.of(context).pop();
          }
        });
      });
    }
    return Stack(children:[Positioned.fill(child:_effectiveIsHost?CreatorLiveRoomLayout(room:room,onExitRequest:_handleExitRequest):PodbeanLiveRoomLayout(room:room,isHost:false,onExitRequest:_handleExitRequest)),if(_effectiveIsHost&&_sessionWarningShown)Positioned(top:0,left:0,right:0,child:MaterialBanner(padding:const EdgeInsets.symmetric(horizontal:16,vertical:10),backgroundColor:AppColors.red,content:const Text('5 minutes remaining in this live session',style:TextStyle(color:Colors.white,fontWeight:FontWeight.w600)),leading:const Icon(Icons.timer_off,color:Colors.white),actions:[TextButton(onPressed:()=>setState(()=>_sessionWarningShown=false),child:const Text('DISMISS',style:TextStyle(color:Colors.white70))),TextButton(onPressed:(){_sessionWarningTimer?.cancel();_sessionEndTimer?.cancel();_toast('Session extended');setState(()=>_sessionWarningShown=false);},child:const Text('EXTEND',style:TextStyle(color:Colors.white,fontWeight:FontWeight.w700)))])),if(!_effectiveIsHost)Positioned(right:14,bottom:92,child:LiveReactionFloatingButton(key:const ValueKey('live-reaction-fab'),roomId:room.id)),Positioned.fill(child:GiftRoomEventLayer(roomId:room.id))]);}
  void _toast(String message){if(mounted)ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content:Text(message),behavior:SnackBarBehavior.floating));}
}
