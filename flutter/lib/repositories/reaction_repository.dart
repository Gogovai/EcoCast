import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';
import '../features/live/live_reaction.dart';
import 'authentication_repository.dart';

abstract class ReactionRepository { List<ReactionType> getReactionTypes(); Stream<List<LiveReaction>> reactionStream(int roomId); Future<void> sendReaction(int roomId, ReactionType type); }
class SupabaseReactionRepository implements ReactionRepository {
  SupabaseReactionRepository({SupabaseClient? client}):_client=client??Supabase.instance.client; final SupabaseClient _client; final Map<int,int> _seq={};
  Future<String?> _roomUuidByPublicId(int id) async {final row=await _client.from('live_audio_rooms').select('\"Id\"').eq('PublicId',id).maybeSingle();return row?['Id'] as String?;}
  static ReactionType _typeFrom(String? value)=>ReactionType.values.firstWhere((t)=>t.name==value,orElse:()=>ReactionType.heart);
  @override List<ReactionType> getReactionTypes()=>ReactionType.values;
  @override Stream<List<LiveReaction>> reactionStream(int roomId){final c=StreamController<List<LiveReaction>>.broadcast();_setup(roomId,c);return c.stream;}
  Future<void> _setup(int roomId,StreamController<List<LiveReaction>> c) async {final uuid=await _roomUuidByPublicId(roomId);if(uuid==null||c.isClosed)return;final recent=await _client.from('live_room_reactions').select('\"ReactionType\",\"CreatedAt\"').eq('RoomId',uuid).order('\"CreatedAt\"',ascending:false).limit(40);if(recent.isNotEmpty&&!c.isClosed)c.add(recent.reversed.map((r)=>LiveReaction(id:_nextId(roomId),type:_typeFrom(r['ReactionType'] as String?),timestamp:dbDateTime(r['CreatedAt'])??DateTime.now())).toList());final myId=_client.auth.currentUser?.id;final channel=_client.channel('live-reactions:$roomId').onPostgresChanges(event:PostgresChangeEvent.insert,schema:'public',table:'live_room_reactions',filter:PostgresChangeFilter(type:PostgresChangeFilterType.eq,column:'RoomId',value:uuid),callback:(payload){if(c.isClosed)return;final row=payload.newRecord;if(myId!=null&&row['UserId']==myId)return;c.add([LiveReaction(id:_nextId(roomId),type:_typeFrom(row['ReactionType'] as String?),timestamp:dbDateTime(row['CreatedAt'])??DateTime.now())]);}).subscribe();c.onCancel=()=>_client.removeChannel(channel);}
  int _nextId(int roomId){final id=(_seq[roomId]??0)+1;_seq[roomId]=id;return id;}
  @override Future<void> sendReaction(int roomId,ReactionType type) async {final uuid=await _roomUuidByPublicId(roomId);if(uuid==null)throw StateError('Live room not found.');try{await _client.rpc('send_live_reaction',params:{'p_room_id':uuid,'p_reaction_type':type.name});}on PostgrestException catch(e){if(e.code!='23503')rethrow;await SupabaseAuthenticationRepository.ensureUserProfile(client:_client);await _client.rpc('send_live_reaction',params:{'p_room_id':uuid,'p_reaction_type':type.name});}}
}

final reactionRepositoryProvider=Provider<ReactionRepository>((ref){
  final client=SupabaseConfig.tryResolveClient();
  if(client!=null) return SupabaseReactionRepository(client:client);
  // This branch is only reachable when Supabase is not initialized (tests/local
  // widget harnesses). A configured production build always uses Supabase.
  if(!SupabaseConfig.isConfigured) throw StateError('Supabase is not configured. Build with production credentials.');
  throw StateError('Supabase is configured but unavailable for live reactions.');
});


