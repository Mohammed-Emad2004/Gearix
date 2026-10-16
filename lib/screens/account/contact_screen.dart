import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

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
      SnackBar(
        content: Text(context.l10n.acctMessageSuccess),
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
          content: Text(context.l10n.acctCopied(label)),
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
          GradientHeader(title: context.l10n.acctContact, height: 74),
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
                context.l10n.acctRealExperts,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 7),
              Text(
                context.l10n.acctRealExpertsHint,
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
        GearixSectionLabel(
          title: context.l10n.acctDirectChannels,
          subtitle: context.l10n.acctCopyHint,
        ),
        GearixSectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _ContactTile(
                icon: Icons.phone_in_talk_outlined,
                title: context.l10n.acctPhone,
                value: '+20 100 000 0000',
                onTap: () =>
                    onCopy(context.l10n.acctPhoneNumber, '+20 100 000 0000'),
              ),
              const Divider(height: 1, indent: 68),
              _ContactTile(
                icon: Icons.email_outlined,
                title: context.l10n.acctEmail,
                value: 'support@gearix.app',
                onTap: () =>
                    onCopy(context.l10n.acctEmailAddress, 'support@gearix.app'),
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
                      context.l10n.acctSupportHours,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      context.l10n.acctSupportHoursValue,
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
        textDirection: TextDirection.ltr,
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
        GearixSectionLabel(
          title: context.l10n.acctSendMessageTitle,
          subtitle: context.l10n.acctIncludeOrderNumber,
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
                      labelText: context.l10n.acctName,
                      prefixIcon: Icon(
                        Icons.person_outline_rounded,
                        color: colors.accent,
                      ),
                    ),
                    validator: (value) => (value?.trim().length ?? 0) < 2
                        ? context.l10n.acctNameError
                        : null,
                  ),
                  const SizedBox(height: 13),
                  TextFormField(
                    controller: emailController,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(
                      labelText: context.l10n.acctEmailAddress,
                      prefixIcon: Icon(
                        Icons.email_outlined,
                        color: colors.accent,
                      ),
                    ),
                    validator: (value) =>
                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(value?.trim() ?? '')
                        ? null
                        : context.l10n.acctEmailError,
                  ),
                  const SizedBox(height: 13),
                  DropdownButtonFormField<String>(
                    initialValue: subject,
                    decoration: InputDecoration(
                      labelText: context.l10n.acctTopic,
                      prefixIcon: Icon(
                        Icons.topic_outlined,
                        color: colors.accent,
                      ),
                    ),
                    isExpanded: true,
                    items: [
                      DropdownMenuItem(
                        value: 'Product Inquiry',
                        child: Text(context.l10n.acctProductInquiry),
                      ),
                      DropdownMenuItem(
                        value: 'Order Status',
                        child: Text(context.l10n.acctOrderStatus),
                      ),
                      DropdownMenuItem(
                        value: 'Warranty & Returns',
                        child: Text(context.l10n.acctWarrantyReturns),
                      ),
                      DropdownMenuItem(
                        value: 'Technical Support',
                        child: Text(context.l10n.acctTechnicalSupport),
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
                      labelText: context.l10n.acctHowCanWeHelp,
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
                        ? context.l10n.acctMessageDetailError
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
                      label: sent
                          ? context.l10n.acctMessageSent
                          : context.l10n.acctSendMessage,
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
