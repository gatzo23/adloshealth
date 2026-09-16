class Medication {
  final String id;
  final String name;
  final String dosage; // z.B. "1 Tablette", "50mg", "10 Tropfen"
  final String timeCategory; // 'morning', 'noon', 'evening', 'night', 'as_needed'
  final String scheduledTime; // z.B. "08:00"
  final String notes; // z.B. "Vor dem Essen mit Wasser"
  final double intervalHours; // Mindestabstand in Stunden bis zur nächsten Einnahme (z.B. 5.0)
  final int isActive; // 1 = aktiv, 0 = archiviert
  final String created;
  final String updated;

  Medication({
    required this.id,
    required this.name,
    this.dosage = '',
    this.timeCategory = 'morning',
    this.scheduledTime = '08:00',
    this.notes = '',
    this.intervalHours = 0.0,
    this.isActive = 1,
    required this.created,
    required this.updated,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'dosage': dosage,
      'time_category': timeCategory,
      'scheduled_time': scheduledTime,
      'notes': notes,
      'interval_hours': intervalHours,
      'is_active': isActive,
      'created': created,
      'updated': updated,
    };
  }

  factory Medication.fromMap(Map<String, dynamic> map) {
    return Medication(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      dosage: map['dosage']?.toString() ?? '',
      timeCategory: map['time_category']?.toString() ?? 'morning',
      scheduledTime: map['scheduled_time']?.toString() ?? '08:00',
      notes: map['notes']?.toString() ?? '',
      intervalHours: (map['interval_hours'] as num?)?.toDouble() ?? 0.0,
      isActive: (map['is_active'] as int?) ?? 1,
      created: map['created']?.toString() ?? '',
      updated: map['updated']?.toString() ?? '',
    );
  }

  Medication copyWith({
    String? id,
    String? name,
    String? dosage,
    String? timeCategory,
    String? scheduledTime,
    String? notes,
    double? intervalHours,
    int? isActive,
    String? created,
    String? updated,
  }) {
    return Medication(
      id: id ?? this.id,
      name: name ?? this.name,
      dosage: dosage ?? this.dosage,
      timeCategory: timeCategory ?? this.timeCategory,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      notes: notes ?? this.notes,
      intervalHours: intervalHours ?? this.intervalHours,
      isActive: isActive ?? this.isActive,
      created: created ?? this.created,
      updated: updated ?? this.updated,
    );
  }
}
