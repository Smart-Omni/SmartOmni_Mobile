import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'so_text.dart';
import 'so_tokens.dart';

/// Ô nhập (bản 3): nhãn nằm trên; ô một dòng bo tròn hẳn (capsule), nhiều
/// dòng bo 20; viền 1px `border`, focus viền 1px `focus` (không vòng màu),
/// lỗi viền danger.
///
/// Dùng trong [Form] như `TextFormField` (có [validator]). Truyền [errorText]
/// khi lỗi đến từ server (vd. sai mật khẩu). [mono] cho mã, số lượng.
class SoTextField extends StatelessWidget {
  const SoTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.helper,
    this.errorText,
    this.errorKey,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.obscureText = false,
    this.enabled = true,
    this.mono = false,
    this.textAlign = TextAlign.start,
    this.prefix,
    this.suffix,
    this.suffixText,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? helper;
  final String? errorText;

  /// Key gắn vào dòng [errorText] (để test tìm được).
  final Key? errorKey;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final bool enabled;
  final bool mono;
  final TextAlign textAlign;
  final Widget? prefix;

  /// Thường là `IconButton` (vd. hiện/ẩn mật khẩu).
  final Widget? suffix;

  /// Đơn vị sau số (vd. "₫"): cùng cỡ chữ và cùng baseline với chữ đang nhập.
  /// Như mọi suffix của Flutter, chỉ hiện khi ô đang focus hoặc đã có chữ.
  final String? suffixText;
  final int maxLines;

  static OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: SoRadius.lgAll,
    borderSide: BorderSide(color: color),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final multiline = !obscureText && maxLines != 1;
    final textStyle = mono
        ? context.soText.code.copyWith(fontSize: 16, height: 22 / 16)
        : context.textTheme.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: context.textTheme.labelLarge?.copyWith(color: c.ink2),
        ),
        const SizedBox(height: SoSpace.s4),
        TextFormField(
          controller: controller,
          validator: validator,
          onChanged: onChanged,
          onFieldSubmitted: onSubmitted,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          inputFormatters: inputFormatters,
          obscureText: obscureText,
          enabled: enabled,
          textAlign: textAlign,
          maxLines: obscureText ? 1 : maxLines,
          style: textStyle?.copyWith(color: enabled ? c.ink : c.muted),
          decoration: InputDecoration(
            hintText: hint,
            helperText: helper,
            error: errorText == null
                ? null
                : Text(
                    errorText!,
                    key: errorKey,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: c.danger,
                    ),
                  ),
            prefixIcon: prefix,
            suffixIcon: suffix,
            suffixText: suffixText,
            suffixStyle: textStyle?.copyWith(color: c.ink2),
            fillColor: enabled ? c.surface : c.fill,
            // Ô nhiều dòng không bo capsule (bị méo), dùng bo 20.
            border: multiline ? _border(c.border) : null,
            enabledBorder: multiline ? _border(c.border) : null,
            disabledBorder: multiline ? _border(c.border) : null,
            focusedBorder: multiline ? _border(c.focus) : null,
            errorBorder: multiline ? _border(c.danger) : null,
            focusedErrorBorder: multiline ? _border(c.danger) : null,
            constraints: const BoxConstraints(minHeight: SoSize.input),
          ),
        ),
      ],
    );
  }
}
