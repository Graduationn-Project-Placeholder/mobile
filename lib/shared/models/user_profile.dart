import 'package:equatable/equatable.dart';
import '../../core/constants/app_constants.dart';

class UserProfile extends Equatable {
  final String id;
  final String email;
  final String? fullName;
  final String role;
  final DateTime createdAt;

  const UserProfile({
    required this.id,
    required this.email,
    this.fullName,
    required this.role,
    required this.createdAt,
  });

  bool get isAdmin => role == AppConstants.roleAdmin;
  bool get isTechnician => role == AppConstants.roleTechnician;
  bool get isResident => role == AppConstants.roleUser;

  @override
  List<Object?> get props => [id, email, fullName, role, createdAt];
}
