import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:is_dental/core/constants/views.dart';

/// Inover Studio's support WhatsApp number, international format, digits
/// only (e.g. '923001234567'). Empty = the "WhatsApp us" button is hidden.
const kHelpWhatsAppNumber = '923015001828';

bool get helpWhatsAppEnabled =>
    RegExp(r'^\d{10,15}$').hasMatch(kHelpWhatsAppNumber);

/// Opens WhatsApp with the clinic already named, so support never has to ask
/// "which clinic are you?". Says what they searched / read, to fill gaps.
Future<void> openHelpWhatsApp(
  BuildContext context,
  WidgetRef ref, {
  String screenLabel = '',
  String searched = '',
  String article = '',
}) async {
  if (!helpWhatsAppEnabled) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final db = ref.read(appDatabaseProvider);
  final name = await db.clinicName() ?? '';
  final id = await db.currentClinicId() ?? '';
  final text = [
    'Assalam o Alaikum, I need help with DentOS.',
    if (name.isNotEmpty || id.isNotEmpty)
      'Clinic: $name${id.isEmpty ? '' : ' ($id)'}',
    if (screenLabel.isNotEmpty) 'Screen: $screenLabel',
    if (article.isNotEmpty) 'Article: $article',
    if (searched.trim().isNotEmpty) 'I searched: "${searched.trim()}"',
    '',
    'My question: ',
  ].join('\n');
  final uri = Uri.https('wa.me', '/$kHelpWhatsAppNumber', {'text': text});
  final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!opened) {
    messenger?.showSnackBar(
      const SnackBar(content: Text("Couldn't open WhatsApp on this computer.")),
    );
  }
}

/// "Still stuck? WhatsApp us" — used in the panel and on the article page.
class HelpWhatsAppButton extends ConsumerWidget {
  const HelpWhatsAppButton({
    super.key,
    this.screenLabel = '',
    this.searched = '',
    this.article = '',
    this.expand = false,
  });
  final String screenLabel, searched, article;
  final bool expand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!helpWhatsAppEnabled) return const SizedBox.shrink();
    final d = context.dent;
    final btn = OutlinedButton.icon(
      onPressed: () => openHelpWhatsApp(
        context,
        ref,
        screenLabel: screenLabel,
        searched: searched,
        article: article,
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: d.tealDeep,
        side: BorderSide(color: d.line),
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      icon: const Icon(Icons.chat_rounded, size: 18),
      label: const Text('Still stuck? WhatsApp us'),
    );
    return expand ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}
