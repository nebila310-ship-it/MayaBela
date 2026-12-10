import 'package:flutter/material.dart';

import 'package:mayabela/platform/skwasm_preview_samples.dart'
    deferred as samples;

/// P3 skwasm spike. Production dart2js builds leave this off.
///
/// Enable with `--dart-define=MAYABELA_SKWASM_PREVIEW=true` on
/// `flutter build web --wasm`.
const bool kSkwasmPreview = bool.fromEnvironment(
  'MAYABELA_SKWASM_PREVIEW',
  defaultValue: false,
);

/// True when this isolate was compiled by dart2wasm (the skwasm path).
const bool kIsDart2Wasm = bool.fromEnvironment('dart.tool.dart2wasm');

/// Login / ERP chip so testers can see whether Wasm or the JS fallback loaded.
String? get skwasmPreviewLabel {
  if (!kSkwasmPreview) return null;
  return kIsDart2Wasm ? 'skwasm' : 'skwasm · JS fallback';
}

/// Tiny marker on login and the ERP top bar. Empty in production builds.
class SkwasmPreviewChip extends StatelessWidget {
  const SkwasmPreviewChip({super.key});

  @override
  Widget build(BuildContext context) {
    final label = skwasmPreviewLabel;
    if (label == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: const Color(0xFF0F766E),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: const Key('skwasm-preview-chip'),
          borderRadius: BorderRadius.circular(20),
          onTap: () async {
            await samples.loadLibrary();
            if (context.mounted) {
              await samples.showSkwasmPreviewSamples(context);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
