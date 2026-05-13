import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Champ de saisie URL avec bouton "Paste" intégré et glow au focus.
/// Accepte un [controller] externe pour pré-remplir l'URL (ex: share intent).
class UrlInputField extends StatefulWidget {
  const UrlInputField({
    super.key,
    required this.onAnalyze,
    required this.onChanged,
    this.isLoading = false,
    this.errorText,
    this.controller,
  });

  final void Function(String url) onAnalyze;
  final void Function(String url) onChanged;
  final bool isLoading;
  final String? errorText;
  final TextEditingController? controller;

  @override
  State<UrlInputField> createState() => _UrlInputFieldState();
}

class _UrlInputFieldState extends State<UrlInputField> {
  late final TextEditingController _controller;
  final _focus = FocusNode();
  bool _ownsController = false;

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else {
      _controller = TextEditingController();
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) {
      _controller.text = data!.text!;
      widget.onChanged(data.text!);
      widget.onAnalyze(data.text!);
    }
  }

  void _submit() {
    if (_controller.text.trim().isNotEmpty) {
      widget.onAnalyze(_controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedBuilder(
          animation: _focus,
          builder: (context, child) {
            final isFocused = _focus.hasFocus;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                // boxShadow: isFocused
                //     ? [
                //         BoxShadow(
                //           color: AppColors.primary.withValues(alpha: 0.15),
                //           blurRadius: 24,
                //           spreadRadius: 2,
                //         ),
                //       ]
                //     : [],
              ),
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                style: AppTextStyles.bodyMedium,
                textInputAction: TextInputAction.go,
                keyboardType: TextInputType.url,
                autocorrect: false,
                onChanged: widget.onChanged,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: 'Colle un lien YouTube, TikTok…',
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.close,
                            color: AppColors.onSurface.withValues(alpha: 0.4),
                            size: 18,
                          ),
                          onPressed: () {
                            _controller.clear();
                            widget.onChanged('');
                          },
                        )
                      : Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: _PasteButton(onTap: _paste),
                        ),
                ),
              ),
            );
          },
        ),

        // Message d'erreur
        if (widget.errorText != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.error_outline,
                  size: 14, color: AppColors.error),
              const SizedBox(width: 6),
              Text(
                widget.errorText!,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.error,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _PasteButton extends StatelessWidget {
  const _PasteButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        'Coller',
        style: AppTextStyles.labelMedium.copyWith(
          color: AppColors.primary,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
