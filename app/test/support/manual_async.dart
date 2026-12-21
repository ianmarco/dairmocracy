import 'dart:async';

class _NeverFires implements Timer {
  @override
  void cancel() {}
  @override
  bool get isActive => true;
  @override
  int get tick => 0;
}

/// Roda [body] num ambiente parecido com o do `flutter test` (FakeAsync):
/// microtasks só executam quando [flush] é chamado e Timers nunca disparam.
/// Serve para pegar código que espera por Futures que só completam com o relógio
/// real (ex.: `await subscription.cancel()`), o que trava os testes de widget.
T runWithManualAsync<T>(T Function(void Function() flush) body) {
  final microtasks = <void Function()>[];
  void flush() {
    var guard = 0;
    while (microtasks.isNotEmpty && guard++ < 100000) {
      microtasks.removeAt(0)();
    }
  }

  final spec = ZoneSpecification(
    scheduleMicrotask: (self, parent, zone, f) => microtasks.add(f),
    createTimer: (self, parent, zone, duration, f) => _NeverFires(),
    createPeriodicTimer: (self, parent, zone, duration, f) => _NeverFires(),
  );
  return runZoned(() => body(flush), zoneSpecification: spec);
}
