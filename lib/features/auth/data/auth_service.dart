import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  AuthService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  static Future<AuthResponse> signUp({
    required String email,
    required String password,
    String? fullName,
    String? username,
    String? country,
    String? city,
    String? phone,
  }) {
    return _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {
        if (fullName?.trim().isNotEmpty == true)
          'full_name': fullName!.trim(),
        if (username?.trim().isNotEmpty == true)
          'username': username!.trim(),
        if (country?.trim().isNotEmpty == true) 'country': country!.trim(),
        if (city?.trim().isNotEmpty == true) 'city': city!.trim(),
        if (phone?.trim().isNotEmpty == true) 'phone': phone!.trim(),
      },
    );
  }

  static Future<void> sendPasswordReset(String email) async {
    final normalized = email.trim();
    if (normalized.isEmpty) {
      throw const AuthException('Adresse e-mail requise.');
    }
    await _client.auth.resetPasswordForEmail(normalized);
  }

  static Future<void> updatePassword(String password) async {
    if (password.length < 8) {
      throw const AuthException('Le mot de passe doit contenir au moins 8 caractères.');
    }
    await _client.auth.updateUser(UserAttributes(password: password));
  }

  static Future<void> signOut() {
    return _client.auth.signOut();
  }

  static User? get currentUser => _client.auth.currentUser;

  static Stream<AuthState> get authStateChanges {
    return _client.auth.onAuthStateChange;
  }
}
