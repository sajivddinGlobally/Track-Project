import 'dart:developer';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Data/ResponseModel/ChildApprovalsResModel.dart';

final childApprovalsProvider =
    FutureProvider.autoDispose<ChildApprovalsResModel>((ref) async {
      final box = Hive.isBoxOpen('userdata') ? Hive.box('userdata') : null;
      final token = box?.get('token')?.toString() ?? '';
      final role = box?.get('role')?.toString().trim().toLowerCase() ?? '';
      if (token.isEmpty || role == 'child' || role == 'company') {
        return ChildApprovalsResModel(success: true, count: 0, data: const []);
      }
      try {
        final service = ref.read(authServiceProvider);
        return await service.getChildApprovalsData();
      } catch (e) {
        log('[ChildApprovalsProvider] Error fetching child approvals: $e');
        return ChildApprovalsResModel(success: false, count: 0, data: const []);
      }
    });
