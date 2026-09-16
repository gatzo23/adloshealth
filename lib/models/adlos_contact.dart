class AdlosContact {
  final String id;
  final String name;
  final String roomKey;
  final String serverUrl;
  final String pairedAt;

  AdlosContact({
    required this.id,
    required this.name,
    required this.roomKey,
    this.serverUrl = 'https://pb.adlos.de',
    required this.pairedAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'roomKey': roomKey,
        'serverUrl': serverUrl,
        'pairedAt': pairedAt,
      };

  factory AdlosContact.fromMap(Map<String, dynamic> map) => AdlosContact(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        roomKey: map['roomKey']?.toString() ?? '',
        serverUrl: map['serverUrl']?.toString() ?? 'https://pb.adlos.de',
        pairedAt: map['pairedAt']?.toString() ?? '',
      );
}
