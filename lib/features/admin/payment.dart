part of 'admin.dart';

class PaymentRequest extends StatefulWidget {
  const PaymentRequest(this.data, this.id, {super.key});
  final BillingData data;
  final int id;
  @override
  State<PaymentRequest> createState() => _PaymentRequestState();
}

class _PaymentRequestState extends State<PaymentRequest> {
  BillingData get b => widget.data;
  final reference = TextEditingController(), note = TextEditingController();
  final scroll = ScrollController();
  Uint8List? proof;
  String filename = '', extension = '';
  String? error;
  bool picking = false, unknown = false;
  String get message => [
    if (reference.text.trim().isNotEmpty)
      'Transfer reference: ${reference.text.trim()}',
    if (note.text.trim().isNotEmpty) note.text.trim(),
  ].join('\n');
  @override
  void dispose() {
    reference.dispose();
    note.dispose();
    scroll.dispose();
    super.dispose();
  }

  void fail(String text) {
    setState(() => error = text);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> pick() async {
    if (picking || b.saving) return;
    setState(() => picking = true);
    try {
      const types = ['jpg', 'jpeg', 'png', 'webp'], max = 5 * 1024 * 1024;
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: types,
      );
      if (file == null || !mounted) return;
      final ext = file.extension?.toLowerCase();
      if (!types.contains(ext) || (await file.length() ?? 0) > max) {
        throw const ApiException('Use a JPG, PNG or WebP image up to 5 MB.');
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty || bytes.length > max) {
        throw const ApiException('Use a JPG, PNG or WebP image up to 5 MB.');
      }
      final decoded = await decodeImageFromList(bytes);
      decoded.dispose();
      if (!mounted) return;
      setState(() {
        proof = bytes;
        filename = file.name;
        extension = ext!;
        error = null;
      });
    } catch (e) {
      if (mounted) {
        fail(
          e is ApiException
              ? e.message
              : 'Unable to read this image. Choose a different file.',
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> submit() async {
    if (b.saving || picking || b.loading || unknown) return;
    FocusScope.of(context).unfocus();
    if (b.method == null) return fail('Choose a payment account.');
    if (proof == null) return fail('Attach your payment screenshot.');
    if (message.length > 1000) {
      return fail(
        'Keep the transfer reference and note within 1000 characters.',
      );
    }
    final ticket = b.c.generation;
    if (b.pending != null &&
        !await showMkConfirmation(
          context,
          title: 'Replace payment request?',
          message: 'This will replace your previous pending request.',
          confirmLabel: 'Replace request',
        )) {
      return;
    }
    if (!mounted || b.closed || b.saving || b.waiting(widget.id)) return;
    error = null;
    b.saving = true;
    b.change();
    try {
      b.c.check(true, ticket);
      final response = await b.c.w.auth.api.submitPlanRequest(
        {
          'subscription_plan_id': '${widget.id}',
          'payment_method_id': '${b.methodId}',
          if (message.isNotEmpty) 'message': message,
        },
        'proof.$extension',
        proof!,
      );
      if (b.closed) return;
      b.c.check(true, ticket);
      if (response is! Map || response['subscription'] is! AdminRow) {
        throw const ApiException('Check the status of your payment request.');
      }
      b.status = response['subscription'];
      if (mounted) {
        proof = null;
        reference.clear();
        note.clear();
        if (scroll.hasClients) scroll.jumpTo(0);
        if (!b.waiting(widget.id) && ModalRoute.of(context)!.isCurrent) {
          context.pop();
          showMkSnackBar(
            context,
            'Payment request submitted.',
            tone: MkTone.success,
          );
        }
      }
      unawaited(b.history.refreshLoaded());
      unawaited(b.c.w.refresh());
    } catch (e) {
      if (!mounted) return;
      unknown = e is! ApiException || e.status == null || e.status! >= 500;
      fail(
        unknown
            ? 'Submission unconfirmed. Refresh Billing to check your request before retrying.'
            : _error(e),
      );
    } finally {
      b.saving = false;
      b.change();
    }
  }

  List<Widget> pending(AdminRow p, AdminRow? plan) {
    final text = (p['message'] ?? '').toString();
    final split = text.startsWith('Transfer reference: ')
        ? text.split('\n')
        : <String>[];
    final ref =
        p['transaction_id'] ??
        (split.isEmpty
            ? ''
            : split.first.substring('Transfer reference: '.length));
    final memo = split.isEmpty ? text : split.skip(1).join('\n');
    return [
      MkPanel(
        child: MkStack(
          children: [
            _heading(
              context,
              MkIcons.clock,
              'Payment request submitted',
              'Your payment request is pending office approval.',
            ),
            if (p['created_at'] != null)
              _small(
                context,
                "Submitted on ${_dateLabel(context, p['created_at'])}",
              ),
          ],
        ),
      ),
      MkPanel(
        title: 'Plan details',
        child: MkStack(
          children: [
            MkKeyValue('Plan', p['plan_name'] ?? plan?['name'] ?? '—'),
            MkKeyValue('Price', _money({...?plan, ...p})),
            if (plan != null)
              MkKeyValue('Billing period', "${plan['duration_days']} days"),
            const MkKeyValue('Status', 'Pending office approval'),
          ],
        ),
      ),
      MkPanel(
        title: 'Payment method',
        child: MkStack(
          children: [
            for (final e in {
              'Bank name': 'payment_bank',
              'Account number': 'payment_account_no',
              'Account name': 'payment_account_name',
            }.entries)
              MkKeyValue(e.key, p[e.value]?.toString() ?? '—'),
          ],
        ),
      ),
      MkPanel(
        child: _heading(
          context,
          MkIcons.image,
          'Payment proof',
          p['payment_screenshot_uploaded'] == true
              ? 'Payment proof received.'
              : 'No payment proof available.',
        ),
      ),
      MkPanel(
        title: 'Transfer reference',
        child: MkStack(
          children: [
            if (ref != '') Text(ref.toString()),
            if (memo != '') Text(memo),
            if (ref == '' && memo == '') const Text('—'),
            const MkNotice(
              message: 'Our office will verify your payment proof. Your plan will activate after approval.',
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> form(AdminRow plan) => [
    if (error != null) MkNotice(message: error!, tone: MkTone.danger),
    _planRow(context, plan),
    _bankPanel(context, b, price: _money(plan)),
    MkPanel(
      child: MkStack(
        children: [
          _heading(
            context,
            MkIcons.image,
            'Payment proof',
            'Upload a screenshot or photo of your bank transfer.',
          ),
          if (proof != null) ...[
            Stack(
              children: [
                Center(
                  child: Image.memory(
                    proof!,
                    height: 145,
                    cacheWidth: 460,
                    fit: BoxFit.contain,
                  ),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: MkDismissButton(
                    label: 'Remove image',
                    onPressed: () => setState(() => proof = null),
                  ),
                ),
              ],
            ),
            _small(context, filename),
          ],
          MkButton(
            label: proof == null ? 'Upload image' : 'Replace image',
            icon: MkIcons.imageSquare,
            variant: MkButtonVariant.secondary,
            onPressed: picking ? null : pick,
          ),
          _small(context, 'JPG, PNG or WebP. Max file size 5 MB.'),
        ],
      ),
    ),
    MkPanel(
      child: MkStack(
        children: [
          MkTextField(
            label: 'Transfer reference (optional)',
            stackedLabel: true,
            controller: reference,
            hint: 'e.g. TXN1234567890',
            onChanged: (_) => setState(() {}),
          ),
          MkTextField(
            label: 'Note (optional)',
            stackedLabel: true,
            controller: note,
            hint: 'Add transfer details if needed',
            maxLines: 3,
            onChanged: (_) => setState(() {}),
          ),
          _small(context, '${message.length}/1000'),
        ],
      ),
    ),
    if (b.pending != null)
      const MkNotice(
        message:
            'Submitting this payment replaces your previous pending request.',
        tone: MkTone.warning,
      ),
    const MkNotice(
      message: 'Your plan will activate after the office reviews and approves your payment.',
    ),
  ];
  @override
  Widget build(BuildContext context) {
    final plan = b.plan(widget.id), waiting = b.waiting(widget.id);
    if (plan == null && !waiting) {
      return MkPageBody(
        child: MkStack(
          children: [
            const MkNotice(message: 'Plan not found.'),
            MkButton(label: 'Back to billing', onPressed: () => context.pop()),
          ],
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: MkRefreshIndicator(
            onRefresh: () => b.load(refresh: true),
            child: SingleChildScrollView(
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: MkSpace.pagePadding,
              child: IgnorePointer(
                ignoring: b.saving,
                child: MkStack(
                  children: [
                    if (b.error != null)
                      MkNotice(message: b.error!, tone: MkTone.danger),
                    if (waiting)
                      ...pending(b.pending!, plan)
                    else
                      MkSectionGrid(minWidth: 340, children: form(plan!)),
                    const LegalLink(LegalPage.billing),
                  ],
                ),
              ),
            ),
          ),
        ),
        MkFormActions(
          secondary: MkButton(
            label: waiting ? 'View billing' : 'Cancel',
            variant: MkButtonVariant.cancel,
            onPressed: b.saving ? null : () => context.pop(),
          ),
          primary: MkButton(
            label: waiting
                ? 'Done'
                : b.saving
                ? 'Checking proof…'
                : 'Submit request',
            busy: b.saving,
            onPressed: waiting
                ? () => context.pop()
                : b.saving || b.loading || picking || unknown
                ? null
                : submit,
          ),
        ),
      ],
    );
  }
}
