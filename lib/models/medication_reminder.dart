class MedicationReminder {
  final String id;
  final String medicationId;
  final String medicationName;
  final String dosage;
  final double intervalHours;
  final String takenAt;
  final String scheduledFor;
  final int isSent;
  final String created;

  MedicationReminder({
    required this.id,
    required this.medicationId,
    required this.medicationName,
    this.dosage = '',
    this.intervalHours = 0.0,
    required this.takenAt,
    required this.scheduledFor,
    this.isSent = 0,
    required this.created,
  });

  bool get isDue {
    try {
      final target = DateTime.parse(scheduledFor);
      return DateTime.now().isAfter(target);
    } catch (_) {
      return false;
    }
  }

  Duration get remainingDuration {
    try {
      final target = DateTime.parse(scheduledFor);
      final diff = target.difference(DateTime.now());
      return diff.isNegative ? Duration.zero : diff;
    } catch (_) {
      return Duration.zero;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'medication_id': medicationId,
      'medication_name': medicationName,
      'dosage': dosage,
      'interval_hours': intervalHours,
      'taken_at': takenAt,
      'scheduled_for': scheduledFor,
      'is_sent': isSent,
      'created': created,
    };
  }

  factory MedicationReminder.fromMap(Map<String, dynamic> map) {
    return MedicationReminder(
      id: map['id']?.toString() ?? '',
      medicationId: map['medication_id']?.toString() ?? '',
      medicationName: map['medication_name']?.toString() ?? '',
      dosage: map['dosage']?.toString() ?? '',
      intervalHours: (map['interval_hours'] as num?)?.toDouble() ?? 0.0,
      takenAt: map['taken_at']?.toString() ?? '',
      scheduledFor: map['scheduled_for']?.toString() ?? '',
      isSent: (map['is_sent'] as int?) ?? 0,
      created: map['created']?.toString() ?? '',
    );
  }

  MedicationReminder copyWith({
    String? id,
    String? medicationId,
    String? medicationName,
    String? dosage,
    double? intervalHours,
    String? takenAt,
    String? scheduledFor,
    int? isSent,
    String? created,
  }) {
    return MedicationReminder(
      id: id ?? this.id,
      medicationId: medicationId ?? this.medicationId,
      medicationName: medicationName ?? this.medicationName,
      dosage: dosage ?? this.dosage,
      intervalHours: intervalHours ?? this.intervalHours,
      takenAt: takenAt ?? this.takenAt,
      scheduledFor: scheduledFor ?? this.scheduledFor,
      isSent: isSent ?? this.isSent,
      created: created ?? this.created,
    );
  }
}
