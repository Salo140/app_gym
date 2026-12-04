class SavedHydrationEntry {
  const SavedHydrationEntry({
    required this.id,
    required this.ownerId,
    required this.amountLitres,
    required this.recordedAt,
  });

  final String id;
  final String ownerId;
  final double amountLitres;
  final DateTime recordedAt;

  Map<String, Object?> toMap() => {
    'id': id,
    'owner_id': ownerId,
    'amount_litres': amountLitres,
    'recorded_at': recordedAt.toUtc().toIso8601String(),
  };

  Map<String, Object?> toLocalMap({required bool synced}) => {
    ...toMap(),
    'synced': synced ? 1 : 0,
  };

  factory SavedHydrationEntry.fromMap(Map<String, Object?> map) {
    final id = map['id'];
    final ownerId = map['owner_id'];
    final amount = map['amount_litres'];
    final recordedAt = map['recorded_at'];
    if (id is! String ||
        id.isEmpty ||
        ownerId is! String ||
        ownerId.isEmpty ||
        amount is! num ||
        !amount.isFinite ||
        amount <= 0 ||
        amount > 4 ||
        recordedAt is! String) {
      throw const FormatException(
        'El consumo de agua tiene un formato inválido.',
      );
    }
    return SavedHydrationEntry(
      id: id,
      ownerId: ownerId,
      amountLitres: amount.toDouble(),
      recordedAt: DateTime.parse(recordedAt),
    );
  }
}
