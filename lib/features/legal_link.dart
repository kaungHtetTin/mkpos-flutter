import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../core/ui/mk_ui.dart';

enum LegalPage {
  privacy('Privacy Policy', 'privacy-policy'),
  center('Legal & policies', 'index'),
  terms('Terms of Service', 'terms-of-service'),
  billing('Subscription & Refund Policy', 'subscription-refunds');

  const LegalPage(this.label, this.slug);
  final String label, slug;
  Uri get uri =>
      Uri.parse(AppConfig.liveApiUrl).resolve('mkpos-plus/$slug.html');
}

class LegalLink extends StatelessWidget {
  const LegalLink(this.page, {super.key});
  final LegalPage page;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => openLegalPage(context, page),
    child: MkLabel(page.label, textAlign: TextAlign.center),
  );
}

void openLegalPage(BuildContext context, LegalPage page, {Widget? action}) {
  Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute<void>(builder: (_) => _PolicyView(page, action)));
}

bool isPolicyDocument(Uri url) =>
    url.isScheme('https') &&
    url.authority == LegalPage.center.uri.authority &&
    RegExp(r'^/public/mkpos-plus/[a-z0-9-]+\.html$').hasMatch(url.path);

class _PolicyView extends StatefulWidget {
  final LegalPage page;
  final Widget? action;
  const _PolicyView(this.page, this.action);
  @override
  State<_PolicyView> createState() => _PolicyViewState();
}

class _PolicyViewState extends State<_PolicyView> {
  WebViewController? controller;
  bool loading = true, failed = false, history = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> external(Uri url) async {
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: SelectableText(url.toString())));
    }
  }

  void error() {
    if (mounted) {
      setState(() {
        failed = true;
        loading = false;
        history = false;
      });
    }
  }

  Future<void> load() async {
    if (WebViewPlatform.instance == null) {
      error();
      return;
    }
    try {
      final web = WebViewController();
      controller = web;
      await web.setJavaScriptMode(JavaScriptMode.disabled);
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri != null && isPolicyDocument(uri)) {
              return NavigationDecision.navigate;
            }
            if (request.isMainFrame &&
                uri != null &&
                ['https', 'mailto', 'tel'].contains(uri.scheme)) {
              external(uri);
            }
            return NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            if (mounted && controller == web) setState(() => loading = true);
          },
          onPageFinished: (_) async {
            final back = await web.canGoBack();
            final title = await web.getTitle();
            if (!mounted || controller != web || failed) return;
            if (title == null || !title.contains('MKPOS Plus')) {
              error();
              return;
            }
            setState(() {
              loading = false;
              history = back;
            });
          },
          onWebResourceError: (e) {
            if (controller == web && e.isForMainFrame == true) error();
          },
          onHttpError: (e) {
            if (controller == web &&
                e.request != null &&
                isPolicyDocument(e.request!.uri)) {
              error();
            }
          },
        ),
      );
      if (!mounted || controller != web) return;
      setState(() {
        loading = true;
        failed = false;
      });
      await web.loadRequest(
        widget.page.uri,
        headers: const {'Cache-Control': 'no-cache'},
      );
    } catch (_) {
      error();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: !history,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && history) controller?.goBack();
    },
    child: MkPageScaffold(
      title: history ? LegalPage.center.label : widget.page.label,
      actions: [if (widget.action != null) widget.action!],
      body: failed
          ? Center(
              child: Padding(
                padding: MkSpace.pagePadding,
                child: MkStack(
                  children: [
                    const MkLabel('Unable to load this policy.'),
                    MkButton(label: 'Retry', onPressed: load),
                    TextButton(
                      onPressed: () => external(widget.page.uri),
                      child: const MkLabel('Open in browser'),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                if (controller != null)
                  WebViewWidget(
                    key: ObjectKey(controller),
                    controller: controller!,
                  ),
                if (loading)
                  const Align(
                    alignment: Alignment.topCenter,
                    child: MkLoadingState(),
                  ),
              ],
            ),
    ),
  );
}
