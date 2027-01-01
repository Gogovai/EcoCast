import 'dart:async';
import 'dart:collection';

class LiveMicrophoneRecoveryGate {
  final Map<Object, Future<void>> _inFlight = HashMap.identity();

  Future<void> run(Object room, Future<void> Function() recover) {
    final existing = _inFlight[room];
    if (existing != null) return existing;

    final completer = Completer<void>();
    final operation = completer.future;
    _inFlight[room] = operation;

    void clearOperation() {
      if (identical(_inFlight[room], operation)) {
        _inFlight.remove(room);
      }
    }

    Future<void>.sync(recover).then<void>(
      (_) {
        clearOperation();
        completer.complete();
      },
      onError: (Object error, StackTrace stackTrace) {
        clearOperation();
        completer.completeError(error, stackTrace);
      },
    );

    return operation;
  }
}
