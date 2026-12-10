import 'package:flutter/material.dart';

/// Compile-time switch for Flutter web code splitting.
///
/// Deferred libraries are always compiled into `*.part.js` so `main.dart.js`
/// stays smaller. When this flag is **false** (the default), those chunks are
/// preloaded after the first login frame so navigation stays snappy. When
/// **true**, chunks download only when the user opens that module.
///
/// Enable lazy loading with:
/// `--dart-define=MAYABELA_DEFERRED_WEB=true`
const bool kDeferredWebLazy = bool.fromEnvironment(
  'MAYABELA_DEFERRED_WEB',
  defaultValue: false,
);

const String kDeferredLoadFailedMessage =
    'Could not load this module. Check your connection and try again.';

/// Loads a deferred library, showing a snackbar when the download fails.
Future<bool> ensureDeferredLibrary(
  BuildContext context,
  Future<void> Function() load,
) async {
  try {
    await load();
    return true;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(kDeferredLoadFailedMessage)));
    }
    return false;
  }
}

/// Pushes [page] after [load] succeeds.
Future<void> pushDeferredPage(
  BuildContext context, {
  required Future<void> Function() load,
  required Widget Function() page,
  bool rootNavigator = false,
}) async {
  final ok = await ensureDeferredLibrary(context, load);
  if (!ok || !context.mounted) return;
  await Navigator.of(
    context,
    rootNavigator: rootNavigator,
  ).push(MaterialPageRoute<void>(builder: (_) => page()));
}

/// Hosts a deferred widget: spinner while the chunk downloads, then [builder].
class DeferredLibraryHost extends StatefulWidget {
  const DeferredLibraryHost({
    super.key,
    required this.load,
    required this.builder,
  });

  final Future<void> Function() load;
  final Widget Function() builder;

  @override
  State<DeferredLibraryHost> createState() => _DeferredLibraryHostState();
}

class _DeferredLibraryHostState extends State<DeferredLibraryHost> {
  late Future<void> _ready = widget.load();

  void _retry() {
    setState(() {
      _ready = widget.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      kDeferredLoadFailedMessage,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _retry,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return widget.builder();
      },
    );
  }
}
