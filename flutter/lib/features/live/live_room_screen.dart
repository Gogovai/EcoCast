import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/supabase_config.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_host_repository.dart';
import '../../repositories/live_repository.dart';
import 'comments/comments.dart';
import 'live_data.dart';
import 'live_host_data.dart';
import 'live_host_provider.dart';
import 'live_reaction_provider.dart';
import 'live_recorder.dart';
import 'live_room_telemetry_provider.dart';
import 'live_voice_service.dart';
import 'widgets/gift_room_event_layer.dart';
import 'widgets/podbean_live_room_layout.dart';
import 'widgets/reaction_fab.dart';

class LiveRoomRouteArgs { const LiveRoomRouteArgs({required this.room, this.isHost=false}); final LiveRoom room; final bool isHost; }
class LiveRoomDeepLinkArgs { const LiveRoomDeepLinkArgs({required this.roomId, this.isHost=false}); final int roomId; final bool isHost; }
class LiveRoomScreen extends ConsumerStatefulWidget { const LiveRoomScreen({super.key,this.room,this.isHost=false,this.roomId}); final LiveRoom? room; final bool isHost; final int? roomId; @override ConsumerState<LiveRoomScreen> createState()=>_LiveRoomScreenState(); }
class _LiveRoomScreenState extends ConsumerState<LiveRoomScreen> {
  LiveRoom? _resolvedRoom; bool _resolving=true; bool _failed=false; bool _joined=false; bool _roomEnded=false; bool _effectiveIsHost=false; Timer? _heartbeat; StreamSubscription<LiveStageStatus>? _stageSubscription; StreamSubscription<String?>? _roomStatusSubscription;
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
      if(!_effectiveIsHost){final user=ref.read(currentUserProvider);final ownerId=await _repo.hostUserId(liveRoom.id);_effectiveIsHost=user?.id!=null&&ownerId==user?.id;}
      if(!mounted)return;
      // Render the real room immediately. Joining membership and LiveKit are
      // transport work and must not block the visual room from appearing.
      setState((){_resolvedRoom=liveRoom;_joined=true;_resolving=false;});
      ref.read(liveCommentProvider.notifier).startListening(liveRoom.id);ref.read(liveReactionProvider.notifier).startListening(liveRoom.id);ref.read(liveHostProvider.notifier).startListening(liveRoom.id);ref.read(liveRoomTelemetryProvider.notifier).startListening(liveRoom.id); _roomStatusSubscription = _repo.roomStatusStream(liveRoom.id).listen((status){ if(!mounted || _roomEnded || status != 'ended') return; _roomEnded = true; _heartbeat?.cancel(); unawaited(_voice.disconnect()); if(mounted){ showDialog<void>(context:context, barrierDismissible:false, builder:(context)=>AlertDialog(backgroundColor:const Color(0xFF252525), title:const Text('Live room ended',style:TextStyle(color:Colors.white)), content:const Text('The host has ended this live room.',style:TextStyle(color:Colors.white70)), actions:[TextButton(onPressed:()=>Navigator.of(context).pop(), child:const Text('OK'))])).then((_){ if(mounted) Navigator.of(context).pop(); }); } });
      if(_effectiveIsHost){await _repo.heartbeatRoom(liveRoom.id);_heartbeat=Timer.periodic(const Duration(seconds:30),(_){if(mounted&&!_roomEnded)_repo.heartbeatRoom(liveRoom.id).catchError((_){});});}
      else{
        try{
          await _repo.joinRoom(liveRoom.id);
          _stageSubscription = ref.read(liveHostRepositoryProvider).stageStatusStream(liveRoom.id).listen((stage) async {
            if(!mounted || _roomEnded) return;
            if(stage.status == StageStatus.speaker){
              await _voice.setPublishEnabled(!stage.isMuted);
            } else if(stage.status == StageStatus.listener){
              await _voice.setPublishEnabled(false);
            }
          }, onError: (Object error, StackTrace stack){debugPrint('[live_room] stage stream failed: $error');});
        }catch(e){debugPrint('[live_room] membership join failed: $e');if(mounted)_toast('Could not join the live room. Please try again.');}
      }
      if(!mounted)return;
      await _connectVoice(liveRoom);
    }catch(e){debugPrint('[live_room] entry failed: $e');if(mounted)setState((){_failed=true;_resolving=false;});}
  }
  Future<void> _connectVoice(LiveRoom room) async { final user=ref.read(currentUserProvider);if(user==null)return;try{await _voice.connect(room.id,canPublish:_effectiveIsHost,user:user);if(_effectiveIsHost&&mounted&&ref.read(liveHostProvider).host?.isRecording==true){final voiceRoom=_voice.room;if(voiceRoom!=null&&!LiveRecorder.instance.isRecording){final ok=await LiveRecorder.instance.start(voiceRoom);if(!ok)_toast('Live audio is active, but recording could not be started.');}}}catch(e){debugPrint('[live_room] voice connection failed: $e');if(mounted)_toast('Could not connect the live audio session.');} }
  @override void dispose(){_heartbeat?.cancel();_stageSubscription?.cancel();_roomStatusSubscription?.cancel();_stageSubscription=null;_roomStatusSubscription=null;final roomId=_room?.id;WidgetsBinding.instance.addPostFrameCallback((_){try{_voice.disconnect();}catch(_){}try{ref.read(liveCommentProvider.notifier).stopListening();}catch(_){}try{ref.read(liveReactionProvider.notifier).stopListening();}catch(_){}try{ref.read(liveHostProvider.notifier).stopListening();}catch(_){}try{ref.read(liveRoomTelemetryProvider.notifier).stopListening();}catch(_){}if(roomId!=null&&roomId!=0&&!_effectiveIsHost)_repo.leaveRoom(roomId).catchError((_){});});super.dispose();}
  Future<void> _handleExitRequest() async {
    if(!_effectiveIsHost){Navigator.of(context).pop();return;}
    final action=await showModalBottomSheet<String>(context:context,backgroundColor:const Color(0xFF252525),builder:(context)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[const SizedBox(height:8),ListTile(title:const Text('Leave live room',style:TextStyle(color:Colors.white)),subtitle:const Text('The room stays live for listeners',style:TextStyle(color:Colors.white54)),onTap:()=>Navigator.pop(context,'leave')),ListTile(title:const Text('End live room',style:TextStyle(color:Color(0xFFFF624E))),subtitle:const Text('Ends the session for everyone',style:TextStyle(color:Colors.white54)),onTap:()=>Navigator.pop(context,'end')),ListTile(title:const Text('Cancel',style:TextStyle(color:Colors.white70)),onTap:()=>Navigator.pop(context)),const SizedBox(height:8)])));
    if(!mounted||action==null)return;if(action=='leave'){Navigator.of(context).pop();return;}
    final confirmed=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(backgroundColor:const Color(0xFF252525),title:const Text('End live room?',style:TextStyle(color:Colors.white)),content:const Text('The live room will close for every listener.',style:TextStyle(color:Colors.white70)),actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('End'))]));
    if(!mounted||confirmed!=true)return;_roomEnded=true;_heartbeat?.cancel();if(LiveRecorder.instance.isRecording){final recording=await LiveRecorder.instance.stop();if(recording!=null)await _uploadRecording(recording.bytes,recording.durationSeconds,recording.mimeType);}await ref.read(liveHostProvider.notifier).endLive();if(mounted)Navigator.of(context).pop();
  }
  Future<void> _uploadRecording(List<int> bytes,int duration,String mimeType) async {
    try {
      final client=SupabaseConfig.tryResolveClient();
      if(client==null)throw StateError('Supabase unavailable');
      final result=await client.functions.invoke('finalize-live-recording',body:{'room_id':_room?.id??widget.roomId,'audio':base64Encode(bytes),'duration':duration,'mime_type':mimeType,'markers':LiveRecorder.instance.markers.map((m)=>m.toJson()).toList(growable:false)});
      debugPrint('[live_room] recording finalization: ${result.data}');
      if(!mounted)return;
      dynamic idValue;
      final data=result.data;
      if(data is Map){idValue=data['episode_id']??data['episodeId']??data['public_id']??data['publicId'];final nested=data['episode'];if(idValue==null&&nested is Map)idValue=nested['PublicId']??nested['publicId'];}
      final episodeId=idValue is num?idValue.toInt():int.tryParse(idValue?.toString()??'');
      if(episodeId!=null&&episodeId>0){await context.push('/live-recording/$episodeId');}else{_toast('Recording saved. Open Creator Studio to finish its metadata.');}
    }catch(e){debugPrint('[live_room] recording finalization failed: $e');if(mounted)_toast('Recording could not be finalized. Please try again from Creator Studio.');}
  }
  @override Widget build(BuildContext context){final room=_room;if(_failed)return Scaffold(backgroundColor:const Color(0xFF151515),body:Center(child:FilledButton(onPressed:()=>Navigator.of(context).pop(),child:const Text('Go Back'))));if(_resolving||room==null||!_joined)return const Scaffold(backgroundColor:Color(0xFF151515),body:Center(child:CircularProgressIndicator(color:Color(0xFFA6D51C),strokeWidth:2.5)));return Stack(children:[Positioned.fill(child:PodbeanLiveRoomLayout(room:room,isHost:_effectiveIsHost,onExitRequest:_handleExitRequest)),if(!_effectiveIsHost)Positioned(right:14,bottom:168,child:LiveReactionFloatingButton(key:const ValueKey('live-reaction-fab'),roomId:room.id)),Positioned.fill(child:GiftRoomEventLayer(roomId:room.id))]);}
  void _toast(String message){if(mounted)ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content:Text(message),behavior:SnackBarBehavior.floating));}
}
