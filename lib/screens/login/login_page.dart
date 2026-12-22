import '../../widgets/lakeside.dart';
import 'terms_checkbox.dart';
import '../../widgets/shuttle_control.dart';
import '../../widgets/display_division.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/auth_provider.dart';
import '../../models/auth_challenge.dart';
import '../../models/login_feedback.dart';
import '../../models/auth_exception.dart';
import './username_field.dart';
import './password_field.dart';
import './auth_verification_dialog.dart';
import '../main/main_page.dart';
import '../../widgets/error_dialog.dart';

enum _LoginStep { idle, requesting, verifying }

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.sessionFailure});
  final AuthFailure? sessionFailure;

  @override
  LoginPageState createState() => LoginPageState();
}

class LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  String _username = '';
  String _password = '';
  bool _agreeToTerms = false;
  bool _missingConsent = false;
  _LoginStep _step = _LoginStep.idle;
  bool get _isLoggingIn => _step != _LoginStep.idle;

  void _showTermsDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('用户须知'),
          content: SingleChildScrollView(
            child: Text(
              '打开预约页时，应用会向我们的统计服务发送随机生成的安装标识、应用版本和设备平台。每天成功上报一次，用于统计活跃安装数、平台和版本分布。安装标识可关联同一次安装在不同日期的活动。统计请求不包含学号、密码或预约内容。',
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: Text('关闭'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void _submit() {
    if (_isLoggingIn || !_formKey.currentState!.validate()) return;
    if (!_agreeToTerms) {
      setState(() => _missingConsent = true);
      return;
    }
    _formKey.currentState!.save();
    FocusManager.instance.primaryFocus?.unfocus();
    _login();
  }

  // Keep authentication feedback next to the inputs. Nothing from a server
  // response is ever used as widget text.
  LoginFeedback? _feedback;
  final _feedbackKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    final failure = widget.sessionFailure;
    if (failure != null) {
      _feedback = LoginFeedback.fromError(AuthException.failure(failure));
    }
  }

  void _clearFeedback() {
    if (_feedback != null) setState(() => _feedback = null);
  }

  void _showFeedback(Object error) {
    if (!mounted) return;
    setState(() => _feedback = LoginFeedback.fromError(error));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _feedbackKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target,
            alignment: .48,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220));
      }
    });
  }

  Widget _fields(BuildContext context, {required bool tabletop}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width < 370;
    final error = _feedback;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 452),
      child: Padding(
        padding: EdgeInsets.symmetric(
            horizontal: compact ? 16 : 22, vertical: tabletop ? 0 : 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Form(
                key: _formKey,
                onChanged: _clearFeedback,
                child: Material(
                  color: colors.surface,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                      side: BorderSide(
                          width: .65,
                          color: colors.outlineVariant
                              .withValues(alpha: dark ? .82 : .7))),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        compact ? 15 : 18,
                        tabletop ? 12 : 18,
                        compact ? 15 : 18,
                        tabletop ? 12 : 17),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                            padding: EdgeInsets.only(
                                left: 3, bottom: tabletop ? 9 : 14),
                            child: Semantics(
                                header: true,
                                child: Text('北大统一认证',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -.35)))),
                        AutofillGroup(
                          onDisposeAction: AutofillContextAction.cancel,
                          child: Material(
                            color: colors.surfaceContainerLow,
                            clipBehavior: Clip.antiAlias,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                    color: error?.credentials == true
                                        ? colors.error
                                        : colors.outlineVariant,
                                    width:
                                        error?.credentials == true ? 1 : .7)),
                            child: Column(children: [
                              UsernameField(
                                  readOnly: _isLoggingIn,
                                  onSaved: (value) => _username = value!.trim(),
                                  validator: (value) => value!.trim().isEmpty
                                      ? '请输入学号、职工号或手机号'
                                      : null),
                              const Divider(indent: 49, endIndent: 14),
                              PasswordField(
                                  readOnly: _isLoggingIn,
                                  onSaved: (value) => _password = value!,
                                  validator: (value) =>
                                      value!.isEmpty ? '请输入密码' : null,
                                  onSubmitted: _submit),
                            ]),
                          ),
                        ),
                        if (error != null)
                          Padding(
                              key: _feedbackKey,
                              padding: const EdgeInsets.only(top: 12),
                              child: _LoginMessage(feedback: error)),
                        const SizedBox(height: 4),
                        TermsCheckbox(
                          value: _agreeToTerms,
                          onChanged: (v) {
                            if (_isLoggingIn) return;
                            setState(() {
                              _agreeToTerms = v ?? false;
                              _missingConsent = false;
                            });
                          },
                          onTermsTap: _showTermsDialog,
                        ),
                        if (_missingConsent)
                          Semantics(
                              liveRegion: true,
                              child: Padding(
                                  padding:
                                      const EdgeInsets.only(left: 6, bottom: 6),
                                  child: Text('请先阅读并同意用户须知',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: colors.error)))),
                        const SizedBox(height: 6),
                        PrimaryAction(
                            label: '登录',
                            busy: _step == _LoginStep.requesting,
                            onPressed: _submit),
                      ],
                    ),
                  ),
                )),
            SizedBox(height: tabletop ? 2 : 9),
            TextButton(
              onPressed: _isLoggingIn ? null : _openOfficialBooking,
              style: TextButton.styleFrom(
                  foregroundColor: colors.onSurfaceVariant),
              child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  children: [
                    Text('在浏览器打开北大班车预约',
                        style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                            color: colors.onSurfaceVariant)),
                    const Icon(Icons.open_in_new_rounded, size: 15)
                  ]),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    // Scaffold removes the inset from its resized body.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final fold =
        activeDivision(context)?.shift(-Offset(padding.left, padding.top));
    return Scaffold(
      body: SafeArea(child: LayoutBuilder(builder: (context, bounds) {
        final w = bounds.maxWidth;
        final h = bounds.maxHeight;
        final form = _fields(context,
            tabletop: fold != null && fold.width > fold.height);
        // If the software keyboard occupies the lower display, keep the
        // entire scrollable viewport above the hinge, including validation.
        if (fold != null &&
            fold.width > fold.height &&
            fold.top > 0 &&
            h - fold.bottom < (keyboard ? 280 : 150)) {
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: fold.top.clamp(0.0, h),
              child: Center(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: form,
                ),
              ),
            ),
          );
        }
        final table = fold != null &&
            fold.width > fold.height &&
            fold.top > 150 &&
            h - fold.bottom > 150;
        final book = fold != null &&
            fold.width <= fold.height &&
            fold.left > 210 &&
            w - fold.right > 230;
        final wide = book || (w >= 700 && !table);
        final compact = h < 705 || _feedback != null || keyboard;
        final lead =
            wide ? (book ? fold.left : w / 2) : (table ? fold.top : 0.0);
        final gap = book
            ? fold.width
            : table
                ? fold.height
                : 0.0;
        final split = wide || table;
        final hideScene = !split &&
            (h < 490 || keyboard && h < 565 || _feedback != null && h < 650);
        final welcome = _Welcome(compact: compact, hideScene: hideScene);
        // The same Form key is moved with the display. Both fields retain
        // their controllers, autofill IDs, selection and signing-in state.
        if (!split) {
          return Center(
              child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              welcome,
              SizedBox(
                  height: hideScene
                      ? 0
                      : compact
                          ? 16
                          : 24),
              form,
            ]),
          ));
        }
        return Flex(
          direction: wide ? Axis.horizontal : Axis.vertical,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
                width: wide ? lead : null,
                height: table ? lead : null,
                child: Center(
                    child:
                        SingleChildScrollView(primary: false, child: welcome))),
            SizedBox(width: wide ? gap : null, height: table ? gap : null),
            Expanded(
                child: Center(
                    child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: form,
            ))),
          ],
        );
      })),
    );
  }

  Future<void> _openOfficialBooking() async {
    final uri = Uri.https('wproc.pku.edu.cn', '/v2/reserve/hallView', {
      'id': '1',
    });
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } on PlatformException {
      // Some Android browsers throw instead of returning false.
    }
    if (mounted) {
      showErrorDialog(context, '无法打开浏览器，请从北大办事大厅进入班车预约');
    }
  }

  Future<void> _login() async {
    if (_isLoggingIn) {
      return;
    }
    setState(() {
      _step = _LoginStep.requesting;
      _feedback = null;
    });

    final authProvider = context.read<AuthProvider>();
    try {
      final challenge = await authProvider.prepareLogin(_username);
      if (!mounted) {
        return;
      }

      AuthVerification? verification;
      if (challenge.requiresVerification) {
        setState(() => _step = _LoginStep.verifying);
        verification = await showAuthVerificationDialog(
          context: context,
          challenge: challenge,
          sendVerificationCode: () =>
              authProvider.sendVerificationCode(_username),
        );
        if (verification == null || !mounted) {
          return;
        }
        setState(() => _step = _LoginStep.requesting);
      }

      await authProvider.login(
        _username,
        _password,
        verification: verification,
      );
      if (mounted) {
        TextInput.finishAutofillContext();
        Navigator.of(context)
            .pushReplacement(MaterialPageRoute(builder: (_) => MainPage()));
      }
    } catch (error) {
      _showFeedback(error);
    } finally {
      _password = '';
      if (mounted) {
        setState(() => _step = _LoginStep.idle);
      }
    }
  }
}

class _LoginMessage extends StatelessWidget {
  const _LoginMessage({required this.feedback});
  final LoginFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final ink = feedback.credentials ? colors.error : colors.onSurface;
    return Semantics(
        container: true,
        liveRegion: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
              color: feedback.credentials
                  ? colors.error.withValues(alpha: .065)
                  : colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14)),
          child: Padding(
              padding: const EdgeInsets.all(13),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                        feedback.credentials
                            ? Icons.error_outline_rounded
                            : Icons.info_outline_rounded,
                        color: feedback.credentials
                            ? colors.error
                            : colors.onSurfaceVariant,
                        size: 19)),
                const SizedBox(width: 8),
                Expanded(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(feedback.title,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: ink, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(feedback.message,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.5,
                              fontSize: 13.5,
                              color: colors.onSurfaceVariant)),
                    ]))
              ])),
        ));
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.compact, required this.hideScene});
  final bool compact;
  final bool hideScene;
  @override
  Widget build(BuildContext context) {
    if (hideScene) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: compact ? 300 : 416),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Lakeside(),
            SizedBox(height: compact ? 10 : 16),
            Semantics(
                header: true,
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                        TextSpan(children: [
                          const TextSpan(text: 'Marchkov '),
                          TextSpan(
                              text: 'Helper',
                              style:
                                  TextStyle(color: theme.colorScheme.primary))
                        ]),
                        style: theme.textTheme.headlineLarge?.copyWith(
                            height: 1.1,
                            fontSize: compact ? 28 : 34,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.05)))),
          ])),
    );
  }
}
