// lib/features/auth/signup_form.dart

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SignupForm extends StatefulWidget {
  const SignupForm({Key? key}) : super(key: key);

  @override
  _SignupFormState createState() => _SignupFormState();
}

class _SignupFormState extends State<SignupForm> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameCtl = TextEditingController();
  final _lastNameCtl = TextEditingController();
  final _usernameCtl = TextEditingController();
  final _emailCtl = TextEditingController();
  final _passwordCtl = TextEditingController();
  final _countryCtl = TextEditingController();
  bool _acceptTerms = false;
  bool _loading = false;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_acceptTerms) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vous devez accepter les conditions.')));
      return;
    }

    setState(() => _loading = true);
    final supabase = Supabase.instance.client;
    try {
      final resp = await supabase.auth.signUp(
        _emailCtl.text.trim(),
        _passwordCtl.text,
      );
      if (resp.error != null) {
        throw Exception(resp.error!.message);
      }
      final user = supabase.auth.currentUser ?? resp.user;
      if (user == null) throw Exception('AUTH_FAILED');

      final up = await supabase.from('profiles').insert({
        'id': user.id,
        'username': _usernameCtl.text.trim(),
        'first_name': _firstNameCtl.text.trim(),
        'last_name': _lastNameCtl.text.trim(),
        'country': _countryCtl.text.trim(),
        'bio': '',
      }).execute();

      if (up.error != null) throw Exception(up.error!.message);

      // navigate or show success
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: ${e.toString()}')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _firstNameCtl.dispose();
    _lastNameCtl.dispose();
    _usernameCtl.dispose();
    _emailCtl.dispose();
    _passwordCtl.dispose();
    _countryCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Créer un compte')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(controller: _firstNameCtl, decoration: const InputDecoration(labelText: 'Prénom'), validator: (v) => v == null || v.isEmpty ? 'Requis' : null),
              const SizedBox(height: 8),
              TextFormField(controller: _lastNameCtl, decoration: const InputDecoration(labelText: 'Nom'), validator: (v) => v == null || v.isEmpty ? 'Requis' : null),
              const SizedBox(height: 8),
              TextFormField(controller: _usernameCtl, decoration: const InputDecoration(labelText: 'Nom d\'utilisateur'), validator: (v) => v != null && v.length >= 3 ? null : '3 caractères min'),
              const SizedBox(height: 8),
              TextFormField(controller: _emailCtl, decoration: const InputDecoration(labelText: 'Email'), keyboardType: TextInputType.emailAddress, validator: (v) => v != null && v.contains('@') ? null : 'Email invalide'),
              const SizedBox(height: 8),
              TextFormField(controller: _passwordCtl, decoration: const InputDecoration(labelText: 'Mot de passe'), obscureText: true, validator: (v) => v != null && v.length >= 8 ? null : '8 caractères min'),
              const SizedBox(height: 8),
              TextFormField(controller: _countryCtl, decoration: const InputDecoration(labelText: 'Pays'), validator: (v) => v == null || v.isEmpty ? 'Requis' : null),
              const SizedBox(height: 12),
              Row(children: [
                Checkbox(value: _acceptTerms, onChanged: (v) { setState(() => _acceptTerms = v ?? false); }),
                Expanded(child: GestureDetector(onTap: () => setState(() => _acceptTerms = !_acceptTerms), child: const Text('J\'accepte les Conditions générales et la Politique de confidentialité'))),
              ]),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _loading ? null : _submit, child: _loading ? const CircularProgressIndicator() : const Text('Créer mon compte')),
            ],
          ),
        ),
      ),
    );
  }
}
