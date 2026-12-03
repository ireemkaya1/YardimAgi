import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isPasswordVisible = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) {
      return 'E-posta adresinizi girin.';
    }

    final emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
    if (!emailPattern.hasMatch(email)) {
      return 'Geçerli bir e-posta adresi girin.';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Şifrenizi girin.';
    }

    return null;
  }

  void _submit() {
    FocusScope.of(context).unfocus();

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    ref
        .read(authControllerProvider.notifier)
        .login(_emailController.text.trim(), _passwordController.text);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final media = MediaQuery.of(context);
    final headerHeight = media.size.height * 0.28;
    final bottomSpacing = media.viewInsets.bottom > 0
        ? AppSpace.xl
        : (media.size.height * 0.085).clamp(AppSpace.xl, 76.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppPalette.surface,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: _headerColor,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: headerHeight,
              child: const CustomPaint(painter: _HeaderCurves()),
            ),
            SafeArea(
              bottom: false,
              child: LayoutBuilder(
                builder: (context, viewport) {
                  final minHeaderHeight = (headerHeight - media.padding.top)
                      .clamp(0.0, double.infinity);
                  final minContentHeight =
                      (viewport.maxHeight -
                              minHeaderHeight -
                              MediaQuery.paddingOf(context).bottom -
                              AppSpace.xl -
                              bottomSpacing)
                          .clamp(0.0, double.infinity);

                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LoginHeader(minHeight: minHeaderHeight),
                        _loginSurface(auth, minContentHeight, bottomSpacing),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _loginSurface(
    AuthState auth,
    double minContentHeight,
    double bottomSpacing,
  ) => DecoratedBox(
    key: const ValueKey('login-surface'),
    decoration: const BoxDecoration(
      color: AppPalette.surface,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppSpace.section),
      ),
    ),
    child: SafeArea(
      top: false,
      child: AppContent(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.xl,
            AppSpace.xl,
            AppSpace.xl,
            bottomSpacing,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minContentHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _LoginIntro(),
                    const SizedBox(height: AppSpace.xl),
                    _loginForm(auth),
                    const SizedBox(height: AppSpace.section),
                  ],
                ),
                const _SecurityNotice(),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _loginForm(AuthState auth) {
    final loading = auth.status == AuthStatus.loading;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final inputStyle = theme.textTheme.bodyLarge?.copyWith(height: 1.25);

    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _emailController,
              style: inputStyle,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              validator: _validateEmail,
              decoration: _fieldDecoration(
                'E-posta',
                Icons.mail_outline_rounded,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              style: inputStyle,
              obscureText: !_isPasswordVisible,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              autocorrect: false,
              enableSuggestions: false,
              validator: _validatePassword,
              onFieldSubmitted: (_) => _submit(),
              decoration: _fieldDecoration(
                'Şifre',
                Icons.lock_outline_rounded,
                suffixIcon: IconButton(
                  tooltip: _isPasswordVisible
                      ? 'Şifreyi gizle'
                      : 'Şifreyi göster',
                  onPressed: () =>
                      setState(() => _isPasswordVisible = !_isPasswordVisible),
                  icon: Icon(
                    _isPasswordVisible
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
              ),
            ),
            if (auth.message case final message?) ...[
              const SizedBox(height: AppSpace.lg),
              AppNotice(
                message,
                icon: Icons.error_outline_rounded,
                tone: AppStatusTone.critical,
              ),
            ],
            const SizedBox(height: AppSpace.xl),
            FilledButton(
              onPressed: loading ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 54),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(
                    Radius.circular(AppRadius.card),
                  ),
                ),
                backgroundColor: AppPalette.emerald,
                foregroundColor: Colors.white,
                disabledBackgroundColor: colors.primaryContainer,
                disabledForegroundColor: colors.onPrimaryContainer,
                textStyle: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: loading
                  ? Semantics(
                      liveRegion: true,
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpace.sm,
                        runSpacing: AppSpace.xs,
                        children: [
                          SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                          const Text(
                            'Giriş yapılıyor…',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  : const Text('Giriş Yap'),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(
    String label,
    IconData icon, {
    Widget? suffixIcon,
  }) {
    const outline = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.action)),
      borderSide: BorderSide(color: AppPalette.divider),
    );
    return InputDecoration(
      labelText: label,
      labelStyle: Theme.of(
        context,
      ).textTheme.bodyLarge?.copyWith(color: AppPalette.muted, height: 1.25),
      isDense: true,
      constraints: const BoxConstraints(minHeight: 56),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: 18,
      ),
      fillColor: Colors.white,
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: const BorderSide(color: AppPalette.emerald, width: 1.5),
      ),
      errorBorder: outline.copyWith(
        borderSide: const BorderSide(color: AppPalette.error),
      ),
      focusedErrorBorder: outline.copyWith(
        borderSide: const BorderSide(color: AppPalette.error, width: 1.5),
      ),
      errorMaxLines: 3,
      prefixIcon: Icon(icon, color: AppPalette.ink),
      prefixIconConstraints: const BoxConstraints(minWidth: 52, minHeight: 48),
      suffixIcon: suffixIcon,
      suffixIconColor: AppPalette.muted,
    );
  }
}

const _headerColor = Color(0xFF056347);

class _LoginHeader extends StatelessWidget {
  const _LoginHeader({required this.minHeight});

  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.xl,
          AppSpace.sm,
          AppSpace.xl,
          AppSpace.lg,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: 64,
                child: CustomPaint(painter: _HandAndHeart()),
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                'YardımAğı',
                textAlign: TextAlign.center,
                style: type.headlineMedium?.copyWith(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                'Afet ve yardım koordinasyon platformu',
                textAlign: TextAlign.center,
                style: type.bodyLarge?.copyWith(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginIntro extends StatelessWidget {
  const _LoginIntro();

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Giriş Yap',
              style: type.headlineMedium?.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Text(
              'Hesabınıza erişerek talepleri yönetin ve görevlerinizi takip edin.',
              style: type.bodyLarge?.copyWith(color: AppPalette.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _SecurityNotice extends StatelessWidget {
  const _SecurityNotice();

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFFE8F5EF),
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          children: [
            const AppIconTile(
              Icons.verified_user_outlined,
              background: Color(0xFFD6EEE4),
              size: 48,
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Güvenli ve yetkili erişim',
                    style: type.titleMedium?.copyWith(height: 1.25),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'Yetkili görevliler ve gönüllüler için güvenli giriş.',
                    style: type.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderCurves extends CustomPainter {
  const _HeaderCurves();

  @override
  void paint(Canvas canvas, Size size) {
    final Size(:width, :height) = size;
    final left = Path()
      ..lineTo(width * 0.3, 0)
      ..cubicTo(
        width * 0.248,
        height * 0.24,
        width * 0.23,
        height * 0.56,
        0,
        height * 0.68,
      )
      ..close();
    final right = Path()
      ..moveTo(width, height * 0.12)
      ..cubicTo(
        width * 0.9,
        height * 0.47,
        width * 0.7,
        height * 0.73,
        width * 0.58,
        height,
      )
      ..lineTo(width, height)
      ..close();
    canvas.drawPath(left, Paint()..color = const Color(0xFF0F7955));
    canvas.drawPath(right, Paint()..color = const Color(0xFF056047));
  }

  @override
  bool shouldRepaint(_HeaderCurves oldDelegate) => false;
}

class _HandAndHeart extends CustomPainter {
  const _HandAndHeart();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    final ink = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final heart = Path()
      ..moveTo(39, 31)
      ..cubicTo(34, 26.6, 24.7, 20.5, 24.7, 13.7)
      ..cubicTo(24.7, 6.6, 33.7, 4, 39, 10.5)
      ..cubicTo(44.3, 4, 53.3, 6.6, 53.3, 13.7)
      ..cubicTo(53.3, 20.5, 44, 26.6, 39, 31)
      ..close();
    final hand = Path()
      ..moveTo(5, 36)
      ..cubicTo(11, 36, 15, 31, 20, 31.5)
      ..lineTo(38.5, 37)
      ..cubicTo(44, 38.8, 42, 44.6, 37, 44)
      ..lineTo(27, 42)
      ..moveTo(42, 40.3)
      ..lineTo(56, 32)
      ..cubicTo(60, 30, 63, 34.2, 59.4, 37.3)
      ..lineTo(45.2, 51)
      ..cubicTo(40, 56, 33, 56.2, 27.3, 54.1)
      ..lineTo(17, 51)
      ..lineTo(5, 54.6)
      ..lineTo(5, 36);

    canvas.drawPath(heart, ink);
    canvas.drawPath(hand, ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HandAndHeart oldDelegate) => false;
}
