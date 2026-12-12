import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';

/// v4.1 §4 — the Paystack page inside the app ("Pay another way": bank
/// transfer, USSD, bank and card). Pops `true` when the page reaches
/// [returnUrl] (that navigation is blocked, so the website is never
/// shown) and `false` when the member closes it. Neither proves payment —
/// the caller always asks `checkout-status`.
class SecurePaymentScreen extends StatefulWidget {
  const SecurePaymentScreen({super.key, required this.url, required this.returnUrl});

  final String url;
  final String returnUrl;

  @override
  State<SecurePaymentScreen> createState() => _SecurePaymentScreenState();
}

class _SecurePaymentScreenState extends State<SecurePaymentScreen> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _done = false;
  String _host = 'checkout.paystack.com';

  static const _webSchemes = {'http', 'https', 'about', 'data', 'javascript', 'blob'};

  /// Any page on our own website counts as "finished": Paystack only
  /// sends the member there at the end, and the website must never show
  /// inside the app (even if the server's return address differs from
  /// the one we were given).
  bool _isReturn(String url) {
    if (url.startsWith(widget.returnUrl)) return true;
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return false;
    final ret = Uri.tryParse(widget.returnUrl);
    if (ret != null && ret.host.isNotEmpty && u.host == ret.host) return true;
    return u.host == 'covenantconnect.app' || u.host.endsWith('.covenantconnect.app');
  }

  void _finish(bool reachedReturn) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(reachedReturn);
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onPageStarted: (url) {
            final host = Uri.tryParse(url)?.host;
            if (mounted && host != null && host.isNotEmpty) setState(() => _host = host);
          },
          onNavigationRequest: (request) {
            final url = request.url;
            if (_isReturn(url)) {
              _finish(true);
              return NavigationDecision.prevent;
            }
            final uri = Uri.tryParse(url);
            if (uri != null && !_webSchemes.contains(uri.scheme)) {
              // A banking app, intent://, tel:, mailto: — hand to the phone.
              launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url != null && _isReturn(url)) _finish(true);
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else {
          _finish(false);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: SafeArea(
          child: Column(
            children: [
              // Screen 82: the app's own title bar, address line and footer
              // around Paystack's page.
              SizedBox(
                height: 56,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 8,
                      child: IconButton(
                        tooltip: 'Close',
                        onPressed: () => _finish(false),
                        icon: const Icon(Icons.close, color: AppColors.cream, size: 28),
                      ),
                    ),
                    Text('Secure payment', style: AppTextStyles.heading()),
                  ],
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF111210),
                  border: Border.symmetric(horizontal: BorderSide(color: AppColors.cream.withOpacity(0.12))),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 18, color: AppColors.muted),
                    const SizedBox(width: 8),
                    Text(_host, style: AppTextStyles.secondary()),
                  ],
                ),
              ),
              if (_progress < 100)
                LinearProgressIndicator(
                  value: _progress / 100,
                  minHeight: 2,
                  color: AppColors.lime,
                  backgroundColor: Colors.transparent,
                ),
              Expanded(child: WebViewWidget(controller: _controller)),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                child: Text(
                  "Finished or changed your mind? Close this screen and we'll check your payment.",
                  style: AppTextStyles.secondary(),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
