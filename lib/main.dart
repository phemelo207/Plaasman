import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:workmanager/workmanager.dart';
import 'cloud.dart';
import 'herd.dart';
import 'home.dart';
import 'style.dart';

const job = 'plaasman-sync';
@pragma('vm:entry-point')
void worker() {
  Workmanager().executeTask((task, input) async {
    final session = await Appwrite.saved();
    if (session == null || Appwrite.demo) return true;
    final herd = await Herd.open(session.user, session);
    try {
      await herd.sync();
      return herd.issue == null;
    } finally {
      await herd.close();
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!Appwrite.demo) await Workmanager().initialize(worker);
  runApp(const PlaasMan());
}

class PlaasMan extends StatefulWidget {
  const PlaasMan({super.key});
  @override
  State<PlaasMan> createState() => _PlaasManState();
}

class _PlaasManState extends State<PlaasMan> {
  Herd? herd;
  bool busy = true;
  String? error;
  final email = TextEditingController(), password = TextEditingController();
  @override
  void initState() {
    super.initState();
    start();
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    herd?.close();
    super.dispose();
  }

  Future<void> start({bool login = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (Appwrite.demo) {
        herd = await Herd.open('demo', null);
      } else {
        final session = login
            ? await Appwrite.login(email.text, password.text)
            : await Appwrite.saved();
        if (session != null) {
          final local = await Herd.open(session.user, session);
          if (local.members.isEmpty) {
            await local.sync();
            if (local.members.isEmpty) {
              await local.close();
              throw Problem(local.issue ?? 'Initial family download failed.');
            }
          }
          await session.remember();
          password.clear();
          herd = local;
          await Workmanager().registerPeriodicTask(
            job,
            job,
            frequency: const Duration(minutes: 30),
            constraints: Constraints(networkType: NetworkType.connected),
          );
        }
      }
    } catch (e) {
      error = Appwrite.demo ? 'Could not open the local herd.' : explain(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> signOut() async {
    final previous = herd!;
    await (previous.remote as Appwrite).signOut();
    await Workmanager().cancelByUniqueName(job);
    setState(() => herd = null);
    await previous.close();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PlaasMan',
    debugShowCheckedModeBanner: false,
    theme: theme(),
    home: herd != null
        ? Home(herd!, signOut)
        : Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Brand(),
                        ),
                        const SizedBox(height: 28),
                        ClipRRect(
                          borderRadius: curve,
                          child: Image.asset(
                            'assets/pasture.png',
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(height: 28),
                        if (busy)
                          const Center(child: CircularProgressIndicator())
                        else ...[
                          if (!Appwrite.demo) ...[
                            const Text('Family sign in', style: heading),
                            gap,
                            const Text(
                              'Use the account set up for you by your family administrator.',
                              style: sub,
                            ),
                            gap,
                            TextField(
                              controller: email,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              decoration: const InputDecoration(
                                labelText: 'Email',
                              ),
                            ),
                            gap,
                            TextField(
                              controller: password,
                              obscureText: true,
                              autofillHints: const [AutofillHints.password],
                              decoration: const InputDecoration(
                                labelText: 'Password',
                              ),
                            ),
                            gap,
                          ],
                          if (error != null) ...[
                            Text(error!, style: const TextStyle(color: rust)),
                            gap,
                          ],
                          FilledButton(
                            onPressed: () => start(login: true),
                            child: Text(
                              Appwrite.demo ? 'Try again' : 'Sign in',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
  );
}
