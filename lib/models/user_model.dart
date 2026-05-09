class UserModel {
  String? id;
  String? email;
  String? fullName;
  String? phoneNumber;
  String? profilePictureUrl;
  DateTime? createdAt;

  UserModel({
    this.id,
    this.email,
    this.fullName,
    this.phoneNumber,
    this.profilePictureUrl,
    this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'email': email,
      'fullName': fullName,
      'phoneNumber': phoneNumber,
      'profilePictureUrl': profilePictureUrl,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory UserModel.fromMap(String id, Map<String, dynamic> map) {
    return UserModel(
      id: id,
      email: map['email'],
      fullName: map['fullName'],
      phoneNumber: map['phoneNumber'],
      profilePictureUrl: map['profilePictureUrl'],
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'])
          : null,
    );
  }
}