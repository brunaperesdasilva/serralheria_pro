class Client {
  final int? id;
  String name;
  String phone;
  String address;
  String email;

  /// Anotações livres sobre o cliente (ex.: "casa de esquina, portão de
  /// garagem"). Campo opcional: clientes antigos ficam com texto vazio.
  String notes;

  Client({
    this.id,
    required this.name,
    required this.phone,
    required this.address,
    required this.email,
    this.notes = '',
  });

  // Converte de Map (Banco) para Objeto (Dart).
  // Os "?? ''" evitam erro se algum campo vier vazio do banco.
  factory Client.fromMap(Map<String, dynamic> json) => Client(
        id: (json['id'] as num?)?.toInt(),
        name: json['name'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        address: json['address'] as String? ?? '',
        email: json['email'] as String? ?? '',
        notes: json['notes'] as String? ?? '',
      );

  // Converte de Objeto (Dart) para Map (Banco)
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'address': address,
      'email': email,
      'notes': notes,
    };
  }
}
