class MedicationLog {
  final String id;
  final String medicationId;
  final String medicationName;
  final String dosage;
  final String date; // YYYY-MM-DD
  final String takenTime; // HH:mm
  final int isTaken; // 1 = genommen, 0 = ausgelassen
  final String notes;
  final String created;

  MedicationLog({
    required this.id,
    required this.medicationId,
    required this.medicationName,
    this.dosage = '',
    required this.date,
    required this.takenTime,
    this.isTaken = 1,
    this.notes = '',
    required this.created,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'medication_id': medicationId,
      'medication_name': medicationName,
      'dosage': dosage,
      'date': date,
      'taken_time': takenTime,
      'is_taken': isTaken,
      'notes': notes,
      'created': created,
    };
  }

  factory MedicationLog.fromMap(Map<String, dynamic> map) {
    return MedicationLog(
      id: map['id']?.toString() ?? '',
      medicationId: map['medication_id']?.toString() ?? '',
      medicationName: map['medication_name']?.toString() ?? '',
      dosage: map['dosage']?.toString() ?? '',
      date: map['date']?.toString() ?? '',
      takenTime: map['taken_time']?.toString() ?? '',
      isTaken: (map['is_taken'] as int?) ?? 1,
      notes: map['notes']?.toString() ?? '',
      created: map['created']?.toString() ?? '',
    );
  }
}
