import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/design/booklynn_tokens.dart';
import '../theme/auth_palette.dart';

class ClayTextField extends StatefulWidget {
  final TextEditingController controller;
  final String hintText;
  final IconData icon;
  final bool isPassword;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final TextInputAction textInputAction;
  final void Function(String)? onFieldSubmitted;
  final bool enabled;

  const ClayTextField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.icon,
    this.isPassword = false,
    this.keyboardType = TextInputType.text,
    this.validator,
    this.textInputAction = TextInputAction.next,
    this.onFieldSubmitted,
    this.enabled = true,
  });

  @override
  State<ClayTextField> createState() => _ClayTextFieldState();
}

class _ClayTextFieldState extends State<ClayTextField> {
  late bool _obscured;
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _obscured = widget.isPassword;
    _focusNode.addListener(_handleFocusChange);
    widget.controller.addListener(_handleControllerChange);
  }

  void _handleFocusChange() {
    if (mounted) {
      setState(() => _isFocused = _focusNode.hasFocus);
    }
  }

  void _handleControllerChange() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    widget.controller.removeListener(_handleControllerChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final inputBg = AuthPalette.inputBgOf(context);

    return FormField<String>(
      validator: (val) => widget.validator?.call(widget.controller.text),
      initialValue: widget.controller.text,
      builder: (fieldState) {
        final hasError = fieldState.hasError;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: BooklynnDurations.fast,
              height: 56,
              decoration: BoxDecoration(
                color: inputBg,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: hasError
                      ? palette.error.withValues(alpha: 0.75)
                      : (_isFocused
                          ? AuthPalette.inputFocusedOf(context)
                          : AuthPalette.inputBorderOf(context)),
                  width: _isFocused ? 1.8 : 1.4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: palette.shadow.withValues(alpha: 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 6, right: 12),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: palette.accent,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Center(
                        child: Icon(
                          widget.icon,
                          color: Colors.white,
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focusNode,
                      enabled: widget.enabled,
                      obscureText: _obscured,
                      autocorrect: !widget.isPassword,
                      enableSuggestions: !widget.isPassword,
                      keyboardType: widget.keyboardType,
                      textInputAction: widget.textInputAction,
                      onSubmitted:
                          widget.enabled ? widget.onFieldSubmitted : null,
                      onChanged: (val) => fieldState.didChange(val),
                      cursorColor: palette.accentDeep,
                      style: GoogleFonts.inter(
                        color: palette.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        hintText: widget.hintText,
                        hintStyle: GoogleFonts.inter(
                          color: palette.inkMuted,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w400,
                        ),
                        filled: true,
                        fillColor: inputBg,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                  if (widget.isPassword)
                    IconButton(
                      tooltip: _obscured ? 'Show password' : 'Hide password',
                      splashRadius: 20,
                      onPressed: () => setState(() => _obscured = !_obscured),
                      icon: Icon(
                        _obscured
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: palette.inkMuted,
                        size: 22,
                      ),
                    )
                  else
                    const SizedBox(width: 14),
                ],
              ),
            ),
            if (hasError)
              Padding(
                padding: const EdgeInsets.only(left: 18, top: 5),
                child: Text(
                  fieldState.errorText ?? '',
                  style: GoogleFonts.inter(
                    color: palette.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
