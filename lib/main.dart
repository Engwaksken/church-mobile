import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/api_client.dart';
import 'core/config.dart';
import 'core/fingerprint.dart';
import 'core/push.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'screens/create_password_screen.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'screens/notifications_screen.dart';
import 'widgets/ui.dart';

final _navigator = GlobalKey<NavigatorState>();
final _messenger = GlobalKey<ScaffoldMessengerState>();

void main() {
  // Secure storage uses a platform channel, which needs the binding before runApp.
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient(baseUrl: AppConfig.apiBaseUrl);
  final session = Session(api: api, store: SecureTokenStore(), fingerprint: DeviceFingerprint())..onSignedIn = () => Push.start(api);
  session.loadBranding();
  Push.onOpened = () => _navigator.currentState?.push(MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
  Push.onForeground = (title, body) => _messenger.currentState?.showSnackBar(SnackBar(
        content: Text(body.isEmpty ? title : '$title\n$body'),
        action: SnackBarAction(label: 'View', onPressed: () => Push.onOpened?.call()),
      ));
  session.restore();
  runApp(MemberApp(session: session));
}

class MemberApp extends StatelessWidget {
  const MemberApp({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: session,
      child: ListenableBuilder(
        listenable: session,
        builder: (context, home) => MaterialApp(
          // The system name from the website's site settings once it has loaded.
          title: session.churchName.isNotEmpty ? session.churchName : AppConfig.appName,
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigator,
          scaffoldMessengerKey: _messenger,
          theme: buildAppTheme(),
          home: home,
        ),
        child: const _Root(),
      ),
    );
  }
}

/// Shows sign-in or the app depending on the session.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final status = session.status;
    return switch (status) {
      SessionStatus.loading => Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ChurchLogo(size: 96),
                const SizedBox(height: 28),
                const CircularProgressIndicator(),
              ],
            ),
          ),
        ),
      SessionStatus.signedOut => const LoginScreen(),
      SessionStatus.signedIn => session.account.mustChangePassword ? const CreatePasswordScreen() : const HomeShell(),
    };
  }
}
