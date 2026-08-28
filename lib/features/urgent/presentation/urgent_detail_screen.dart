import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../theme/app_theme.dart';
import '../../messaging/data/messaging_service.dart';
import '../../messaging/presentation/chat_screen.dart';
import '../data/urgent_service.dart';
import '../domain/urgent_need.dart';

class UrgentDetailScreen extends StatefulWidget {
  const UrgentDetailScreen({super.key, required this.urgencyId});
  final String urgencyId;

  @override
  State<UrgentDetailScreen> createState() => _UrgentDetailScreenState();
}

class _UrgentDetailScreenState extends State<UrgentDetailScreen> {
  UrgentNeed? _need;
  List<Map<String, dynamic>> _responses = [];
  bool _loading = true;
  bool _busy = false;
  bool _changed = false;

  String? get _userId => Supabase.instance.client.auth.currentUser?.id;
  bool get _isAuthor => _need?.authorId != null && _need!.authorId == _userId;
  Map<String, dynamic>? get _myResponse => _responses.where((r) => r['responder_id'] == _userId).cast<Map<String, dynamic>>().firstOrNull;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await UrgentService.expireOldUrgencies();
      final need = await UrgentService.getUrgency(widget.urgencyId);
      final responses = await UrgentService.getResponses(widget.urgencyId);
      if (!mounted) return;
      setState(() { _need = need; _responses = responses; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _respond() async {
    if (_need == null || _busy || !_need!.isActive) return;
    final controller = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Je peux aider'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          maxLength: 1000,
          decoration: const InputDecoration(
            hintText: 'Explique brièvement comment tu peux aider…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Proposer mon aide')),
        ],
      ),
    );
    controller.dispose();
    if (message == null) return;
    setState(() => _busy = true);
    try {
      await UrgentService.respondToUrgency(urgencyId: _need!.id, message: message);
      _changed = true;
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Proposition envoyée. L’auteur a été averti.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _accept(Map<String, dynamic> response) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await UrgentService.setResponseStatus(responseId: response['id'].toString(), status: 'accepted');
      _changed = true;
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _withdraw() async {
    final response = _myResponse;
    if (response == null || _busy) return;
    setState(() => _busy = true);
    try {
      await UrgentService.setResponseStatus(responseId: response['id'].toString(), status: 'withdrawn');
      _changed = true;
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _mobilize() async {
    if (_need == null || _busy) return;
    setState(() => _busy = true);
    try { await UrgentService.startMobilization(_need!.id); _changed = true; await _load(); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(e)))); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _resolve() async {
    if (_need == null || _busy) return;
    setState(() => _busy = true);
    try { await UrgentService.resolveUrgency(_need!.id); _changed = true; await _load(); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(e)))); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _messageAuthor() async {
    final authorId = _need?.authorId;
    if (authorId == null) return;
    try {
      final id = await MessagingService.getOrCreateDirectConversation(authorId);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(conversationId: id, title: 'À propos de : ${_need!.title}')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de contacter l’auteur.')));
    }
  }

  String _friendlyError(Object e) {
    final text = e.toString();
    if (text.contains('AUTHOR_CANNOT_RESPOND')) return 'L’auteur ne peut pas répondre à sa propre urgence.';
    if (text.contains('URGENCY_NOT_ACTIVE') || text.contains('URGENCY_EXPIRED')) return 'Cette urgence n’est plus active.';
    if (text.contains('FORBIDDEN')) return 'Cette action n’est pas autorisée.';
    return 'Action impossible. Vérifie ta connexion et réessaie.';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(canPop: false, onPopInvokedWithResult: (didPop, result) { if (!didPop) Navigator.pop(context, _changed); }, child: Scaffold(
      appBar: AppBar(title: const Text('Urgence')),
      body: _loading ? const Center(child: CircularProgressIndicator(strokeWidth: 2)) : _need == null ? const Center(child: Text('Urgence introuvable.')) : _content(_need!),
    ));
  }

  Widget _content(UrgentNeed need) {
    final color = switch (need.severity) { UrgentSeverity.critical => TchakaTheme.danger, UrgentSeverity.high => TchakaTheme.warning, UrgentSeverity.medium => TchakaTheme.info };
    final myResponse = _myResponse;
    return RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.fromLTRB(20,16,20,36), children: [
      Row(children: [
        _badge(need.severity == UrgentSeverity.critical ? 'CRITIQUE' : need.severity == UrgentSeverity.high ? 'ÉLEVÉE' : 'MODÉRÉE', color),
        const SizedBox(width: 8),
        _badge(need.status == UrgentStatus.mobilizing ? 'MOBILISATION' : need.status == UrgentStatus.resolved ? 'RÉSOLUE' : 'ACTIVE', need.status == UrgentStatus.mobilizing ? TchakaTheme.success : color),
      ]),
      const SizedBox(height: 14),
      Text(need.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      Text(need.description),
      if (need.location?.trim().isNotEmpty == true) ...[const SizedBox(height: 16), Row(children: [const Icon(Icons.place_outlined,size:18),const SizedBox(width:6),Text(need.location!)])],
      if (need.category.isNotEmpty) ...[const SizedBox(height:8),Row(children: [const Icon(Icons.label_outline_rounded,size:18),const SizedBox(width:6),Text(need.category)])],
      if (need.expiresAt != null) ...[const SizedBox(height:8),Row(children: [const Icon(Icons.timer_outlined,size:18),const SizedBox(width:6),Text('Expire le ${_date(need.expiresAt!)}')])],
      const SizedBox(height: 22),
      if (!_isAuthor && need.isActive) ...[
        if (myResponse == null || myResponse['status'] == 'withdrawn' || myResponse['status'] == 'declined')
          SizedBox(width: double.infinity,height:50,child: FilledButton.icon(onPressed: _busy ? null : _respond, icon: const Icon(Icons.volunteer_activism_outlined), label: const Text('Je peux aider')))
        else ...[
          _responseState(myResponse),
          const SizedBox(height:10),
          OutlinedButton.icon(onPressed: _busy ? null : _withdraw, icon: const Icon(Icons.undo_rounded), label: const Text('Retirer ma proposition')),
        ],
        const SizedBox(height:10),
        OutlinedButton.icon(onPressed: _messageAuthor, icon: const Icon(Icons.chat_bubble_outline_rounded), label: const Text('Contacter l’auteur')),
      ],
      if (_isAuthor && need.status != UrgentStatus.resolved && need.status != UrgentStatus.expired) ...[
        if (need.status != UrgentStatus.mobilizing) SizedBox(width:double.infinity,height:50,child:OutlinedButton.icon(onPressed:_busy?null:_mobilize,icon:const Icon(Icons.groups_outlined),label:const Text('Démarrer la mobilisation'))),
        const SizedBox(height:10),
        SizedBox(width:double.infinity,height:50,child:FilledButton.icon(onPressed:_busy?null:_resolve,icon:const Icon(Icons.check_circle_outline_rounded),label:const Text('Marquer comme résolu'))),
      ],
      if (_isAuthor) ...[
        const SizedBox(height:28),
        Text('Personnes mobilisées', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w800)),
        const SizedBox(height:8),
        if (_responses.isEmpty) const Text('Aucune proposition pour le moment. Les personnes ciblées seront notifiées dès qu’elles correspondent à cette urgence.')
        else ..._responses.map(_responseCard),
      ],
    ]));
  }

  Widget _responseCard(Map<String,dynamic> r) {
    final status = r['status']?.toString() ?? 'offered';
    return Card(margin: const EdgeInsets.only(bottom:8), child: Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[const CircleAvatar(radius:18,child:Icon(Icons.person_outline)),const SizedBox(width:10),Expanded(child:Text('Utilisateur',style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w700))),_statusChip(status)]),
      if ((r['message']?.toString() ?? '').isNotEmpty) ...[const SizedBox(height:10),Text(r['message'].toString())],
      if (status == 'offered') ...[const SizedBox(height:10),SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:_busy?null:()=>_accept(r),icon:const Icon(Icons.check_rounded),label:const Text('Accepter cette aide')))],
    ])));
  }

  Widget _responseState(Map<String,dynamic> r) => Card(child:ListTile(leading:const Icon(Icons.volunteer_activism_rounded),title:const Text('Proposition envoyée'),subtitle:Text(r['status'] == 'accepted' ? 'L’auteur a accepté ton aide.' : 'En attente de réponse de l’auteur.')));
  Widget _statusChip(String s) => Chip(label:Text(s == 'accepted' ? 'Acceptée' : s == 'declined' ? 'Refusée' : s == 'withdrawn' ? 'Retirée' : 'En attente'));
  Widget _badge(String text, Color color) => Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:5),decoration:BoxDecoration(color:color.withValues(alpha:.14),borderRadius:BorderRadius.circular(20)),child:Text(text,style:TextStyle(color:color,fontSize:11,fontWeight:FontWeight.w800)));
  String _date(DateTime d) => '${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year} ${d.hour.toString().padLeft(2,'0')}:${d.minute.toString().padLeft(2,'0')}';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
