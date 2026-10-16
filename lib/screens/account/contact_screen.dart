import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';

class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key});

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController(text: 'Gearix Customer');
  final _emailController = TextEditingController(text: 'customer@gearix.app');
  final _messageController = TextEditingController();
  String _subject = 'Product Inquiry';
  bool _sent = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _sent = true);
    _messageController.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Message sent. Our support team will contact you shortly.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _sent = false);
  }

  void _copyContact(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$label copied to clipboard'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          const GradientHeader(title: 'Contact Support', height: 74),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final horizontal = constraints.maxWidth >= 700 ? 24.0 : 16.0;
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      horizontal,
                      18,
                      horizontal,
                      32,
                    ),
                    child: GearixContentWidth(
                      maxWidth: 980,
                      child: GearixEntrance(
                        child: GearixResponsiveSplit(
                          breakpoint: 760,
                          primaryFlex: 4,
                          secondaryFlex: 6,
                          primary: _SupportDetails(onCopy: _copyContact),
                          secondary: _MessageForm(
                            formKey: _formKey,
                            nameController: _nameController,
                            emailController: _emailController,
                            messageController: _messageController,
                            subject: _subject,
                            sent: _sent,
                            onSubjectChanged: (value) =>
                                setState(() => _subject = value),
                            onSend: _sendMessage,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SupportDetails extends StatelessWidget {
  const _SupportDetails({required this.onCopy});

  final void Function(String label, String value) onCopy;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: ShapeDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colors.primary.withValues(alpha: context.isDark ? .24 : .14),
                colors.card,
              ],
            ),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(18)),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const GearixIconPanel(
                icon: Icons.support_agent_rounded,
                size: 52,
                iconSize: 27,
              ),
              const SizedBox(height: 16),
              Text(
                'Hardware help from real experts',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 7),
              Text(
                'Tell us what you are building, buying, or troubleshooting. We usually reply within one business day.',
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const GearixSectionLabel(
          title: 'Direct channels',
          subtitle: 'Tap a detail to copy it.',
        ),
        GearixSectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _ContactTile(
                icon: Icons.phone_in_talk_outlined,
                title: 'Phone',
                value: '+20 100 000 0000',
                onTap: () => onCopy('Phone number', '+20 100 000 0000'),
              ),
              const Divider(height: 1, indent: 68),
              _ContactTile(
                icon: Icons.email_outlined,
                title: 'Email',
                value: 'support@gearix.app',
                onTap: () => onCopy('Email address', 'support@gearix.app'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GearixSectionCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const GearixIconPanel(
                icon: Icons.schedule_rounded,
                size: 40,
                iconSize: 20,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Support hours',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      'Saturday – Thursday\n9:00 AM – 9:00 PM',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: GearixIconPanel(icon: icon, size: 40, iconSize: 20),
      title: Text(
        title,
        style: TextStyle(color: colors.textSecondary, fontSize: 11.5),
      ),
      subtitle: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      trailing: Icon(Icons.copy_rounded, color: colors.accent, size: 19),
      onTap: onTap,
    );
  }
}

class _MessageForm extends StatelessWidget {
  const _MessageForm({
    required this.formKey,
    required this.nameController,
    required this.emailController,
    required this.messageController,
    required this.subject,
    required this.sent,
    required this.onSubjectChanged,
    required this.onSend,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController nameController;
  final TextEditingController emailController;
  final TextEditingController messageController;
  final String subject;
  final bool sent;
  final ValueChanged<String> onSubjectChanged;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GearixSectionLabel(
          title: 'Send a message',
          subtitle:
              'Include an order number when your question is order-related.',
          icon: Icons.forum_outlined,
        ),
        GearixSectionCard(
          padding: const EdgeInsets.all(20),
          child: AutofillGroup(
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: nameController,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    decoration: InputDecoration(
                      labelText: 'Name',
                      prefixIcon: Icon(
                        Icons.person_outline_rounded,
                        color: colors.accent,
                      ),
                    ),
                    validator: (value) => (value?.trim().length ?? 0) < 2
                        ? 'Enter your name'
                        : null,
                  ),
                  const SizedBox(height: 13),
                  TextFormField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(
                      labelText: 'Email address',
                      prefixIcon: Icon(
                        Icons.email_outlined,
                        color: colors.accent,
                      ),
                    ),
                    validator: (value) =>
                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(value?.trim() ?? '')
                        ? null
                        : 'Enter a valid email address',
                  ),
                  const SizedBox(height: 13),
                  DropdownButtonFormField<String>(
                    initialValue: subject,
                    decoration: InputDecoration(
                      labelText: 'Topic',
                      prefixIcon: Icon(
                        Icons.topic_outlined,
                        color: colors.accent,
                      ),
                    ),
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                        value: 'Product Inquiry',
                        child: Text('Product Inquiry'),
                      ),
                      DropdownMenuItem(
                        value: 'Order Status',
                        child: Text('Order Status'),
                      ),
                      DropdownMenuItem(
                        value: 'Warranty & Returns',
                        child: Text('Warranty & Returns'),
                      ),
                      DropdownMenuItem(
                        value: 'Technical Support',
                        child: Text('Technical Support'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) onSubjectChanged(value);
                    },
                  ),
                  const SizedBox(height: 13),
                  TextFormField(
                    controller: messageController,
                    minLines: 4,
                    maxLines: 7,
                    maxLength: 600,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'How can we help?',
                      alignLabelWithHint: true,
                      prefixIcon: Padding(
                        padding: const EdgeInsets.only(bottom: 70),
                        child: Icon(
                          Icons.edit_note_rounded,
                          color: colors.accent,
                        ),
                      ),
                    ),
                    validator: (value) => (value?.trim().length ?? 0) < 10
                        ? 'Please add a little more detail'
                        : null,
                  ),
                  const SizedBox(height: 18),
                  AnimatedSwitcher(
                    duration:
                        (MediaQuery.maybeOf(context)?.disableAnimations ??
                            false)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    child: GradientButton(
                      key: ValueKey(sent),
                      label: sent ? 'Message Sent' : 'Send Message',
                      icon: sent ? Icons.check_rounded : Icons.send_rounded,
                      onPressed: sent ? null : onSend,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
