import 'package:flutter_riverpod/flutter_riverpod.dart';

class ViewArguments {
  final Map<String, dynamic> data;
  ViewArguments(this.data);
}

class ViewArgumentsNotifier extends StateNotifier<Map<String, dynamic>> {
  ViewArgumentsNotifier() : super({});

  void setArguments(String viewId, Map<String, dynamic> args) {
    state = {...state, viewId: args};
  }

  Map<String, dynamic>? getArgs(String viewId) {
    return state[viewId];
  }

  void clearArgs(String viewId) {
    final newState = Map<String, dynamic>.from(state);
    newState.remove(viewId);
    state = newState;
  }
}

final viewArgumentsProvider = StateNotifierProvider<ViewArgumentsNotifier, Map<String, dynamic>>((ref) {
  return ViewArgumentsNotifier();
});
