import 'package:flutter/material.dart';

import 'brand.dart';

/// A compact name dialog that stays usable when the on-screen keyboard opens
/// in landscape. It avoids the inner scrolling that can clip the title and
/// text field in AlertDialog.
class ToneTextPromptDialog extends StatefulWidget {
  const ToneTextPromptDialog({
    super.key,
    required this.title,
    required this.initialValue,
    required this.confirmLabel,
    this.hintText = 'Preset name',
    this.fieldLabel,
  });

  final String title;
  final String initialValue;
  final String confirmLabel;
  final String hintText;
  final String? fieldLabel;

  @override
  State<ToneTextPromptDialog> createState() => _ToneTextPromptDialogState();
}

class _ToneTextPromptDialogState extends State<ToneTextPromptDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboardOpen = media.viewInsets.bottom > 0;
    final availableHeight = media.size.height - media.viewInsets.bottom;
    final compact = keyboardOpen || availableHeight < 300;

    return Dialog(
      backgroundColor: const Color(0xFF101922),
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 20,
        vertical: compact ? 6 : 16,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ToneRadii.expanded),
        side: const BorderSide(color: Color(0x24FFFFFF)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: EdgeInsets.all(compact ? 10 : 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFFE2E8F0),
                    fontSize: compact
                        ? ToneTypeScale.label
                        : ToneTypeScale.titleEmphasis,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                SizedBox(height: compact ? 6 : 12),
                TextField(
                  controller: _controller,
                  autofocus: true,
                  maxLength: 80,
                  textInputAction: TextInputAction.done,
                  style: const TextStyle(
                    color: Color(0xFFE2E8F0),
                    fontSize: ToneTypeScale.label,
                  ),
                  decoration: InputDecoration(
                    labelText: widget.fieldLabel,
                    hintText: widget.hintText,
                    counterText: '',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                SizedBox(height: compact ? 6 : 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          ToneControlMetrics.minTapTarget,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: ToneSpacing.sm,
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: ToneSpacing.xs),
                    FilledButton(
                      onPressed: _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          ToneControlMetrics.minTapTarget,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: ToneSpacing.md,
                        ),
                      ),
                      child: Text(widget.confirmLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
