import 'dart:math';

final _random = Random.secure();

/// A fresh `Idempotency-Key` (contract: 8–128 of `[A-Za-z0-9_.:-]`).
String newIdempotencyKey(String prefix) =>
    '$prefix-${List.generate(32, (_) => _random.nextInt(16).toRadixString(16)).join()}';
