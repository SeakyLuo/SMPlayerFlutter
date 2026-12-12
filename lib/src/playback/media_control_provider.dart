import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'media_control_model.dart';

final mediaControlControllerProvider =
    ChangeNotifierProvider<MediaControlController>((ref) {
      return MediaControlController();
    });

// Set only when the requested queue item is ready to become the active track.
final previousQueueTargetProvider = StateProvider<int?>((ref) => null);
