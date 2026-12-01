enum UserRole {
  attendant('ATTENDANT', 'Saha görevlisi'),
  volunteer('VOLUNTEER', 'Gönüllü'),
  admin('ADMIN', 'Yönetici');

  const UserRole(this.code, this.label);

  final String code;
  final String label;
}

class AuthUser {
  const AuthUser({
    required this.name,
    required this.email,
    required this.role,
    this.center,
  });

  final String name;
  final String email;
  final UserRole role;
  final String? center;
}
