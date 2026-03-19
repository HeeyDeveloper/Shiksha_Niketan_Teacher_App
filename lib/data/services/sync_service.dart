// ignore_for_file: unawaited_futures

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import './offline_cache_service.dart';

/// Represents a single data mutation task to be synchronized with the server.
class SyncTask {
  final String id;
  final String table;
  final String operation; // 'INSERT', 'UPDATE', 'DELETE'
  final Map<String, dynamic> data;
  final DateTime timestamp;

  SyncTask({
    required this.id,
    required this.table,
    required this.operation,
    required this.data,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'table': table,
    'operation': operation,
    'data': data,
    'timestamp': timestamp.toIso8601String(),
  };

  factory SyncTask.fromJson(Map<String, dynamic> json) => SyncTask(
    id: json['id'],
    table: json['table'],
    operation: json['operation'],
    data: Map<String, dynamic>.from(json['data']),
    timestamp: DateTime.parse(json['timestamp']),
  );
}

/// Service that manages a queue of synchronization tasks for offline writes.
class SyncService {
  static const _queueKey = 'sync_queue';
  static final SyncService _instance = SyncService._();
  factory SyncService() => _instance;
  SyncService._();

  final _supabase = Supabase.instance.client;
  final _offlineCache = OfflineCacheService();
  bool _isSyncing = false;

  /// Adds a mutation task to the synchronization queue.
  Future<void> addToQueue({
    required String table,
    required String operation,
    required Map<String, dynamic> data,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final queueJson = prefs.getStringList(_queueKey) ?? [];
      
      final task = SyncTask(
        id: const Uuid().v4(),
        table: table,
        operation: operation,
        data: data,
        timestamp: DateTime.now(),
      );
      
      queueJson.add(jsonEncode(task.toJson()));
      await prefs.setStringList(_queueKey, queueJson);
      debugPrint('SyncService: Added $operation to $table queue.');
      
      // Try to flush immediately if online
      attemptSync();
    } catch (e) {
      debugPrint('SyncService: Failed to add to queue: $e');
    }
  }

  /// Attempts to synchronize all pending tasks in the queue.
  Future<void> attemptSync() async {
    if (_isSyncing) return;
    
    final isOnline = await _offlineCache.isOnline();
    if (!isOnline) return;

    _isSyncing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final queueJson = prefs.getStringList(_queueKey) ?? [];
      if (queueJson.isEmpty) {
         _isSyncing = false;
         return;
      }

      debugPrint('SyncService: Starting sync for ${queueJson.length} tasks...');
      
      List<String> remainingTasks = [];
      for (final taskStr in queueJson) {
        final task = SyncTask.fromJson(jsonDecode(taskStr));
        final success = await _processTask(task);
        if (!success) {
          remainingTasks.add(taskStr);
        }
      }
      
      await prefs.setStringList(_queueKey, remainingTasks);
      debugPrint('SyncService: Sync completed. ${queueJson.length - remainingTasks.length} succeeded.');
    } catch (e) {
      debugPrint('SyncService: Sync failed: $e');
    } finally {
      _isSyncing = false;
    }
  }

  Future<bool> _processTask(SyncTask task) async {
    try {
      switch (task.operation) {
        case 'INSERT':
          await _supabase.from(task.table).insert(task.data);
          break;
        case 'UPDATE':
          final id = task.data['id'];
          if (id == null) return false;
          await _supabase.from(task.table).update(task.data).eq('id', id);
          break;
        case 'DELETE':
          final id = task.data['id'];
          if (id == null) return false;
          await _supabase.from(task.table).delete().eq('id', id);
          break;
        default:
          return false;
      }
      return true;
    } catch (e) {
      debugPrint('SyncService: Task ${task.id} failed: $e');
      return false;
    }
  }
}
