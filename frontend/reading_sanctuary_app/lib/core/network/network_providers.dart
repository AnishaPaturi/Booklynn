import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/authentication/presentation/providers/auth_provider.dart';

import '../../features/reader/presentation/providers/reader_provider.dart';
import 'api_client.dart';
import 'api_config.dart';

final apiClientProvider = Provider<ApiClient>((ref) {
  // Capture the stable StateController, not the changing token value.
  final tokenController = ref.read(authTokenProvider.notifier);

  return ApiClient(
    tokenProvider: () => tokenController.state,

    onUnauthorized: () {
      final rejectedToken = tokenController.state;
      if (rejectedToken != null) {
        unawaited(ref.read(authNotifierProvider.notifier).expireSession(rejectedToken));
      }
    },

    baseUrl: ApiConfig.baseUrl,
  );
});
