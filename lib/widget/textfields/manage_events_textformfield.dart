import 'package:agencies_app/view/theme/textstyle_theme.dart';
import 'package:flutter/material.dart';

class ManageEventsTextFormField extends StatelessWidget {
  const ManageEventsTextFormField({
    super.key,
    required this.hintText,
    this.controller,
    this.keyboardType = TextInputType.name,
    required this.checkValidation,
  });

  final String hintText;
  final TextInputType keyboardType;
  final TextEditingController? controller;
  final String? Function(String?) checkValidation;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return TextFormField(
      controller: controller,
      validator: checkValidation,
      cursorColor: Theme.of(context).colorScheme.onBackground,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        // A visible fill, not just a thin border, marks the field boundary —
        // a hairline-width OutlineInputBorder with no fill can render with
        // its bottom edge effectively invisible on some Android GPUs.
        filled: true,
        fillColor: isLight
            ? const Color.fromARGB(162, 232, 236, 244)
            : Theme.of(context).colorScheme.primary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(width: 1.2),
        ),
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(
            color: Color.fromARGB(156, 158, 158, 158),
            width: 1.2,
          ),
          borderRadius: BorderRadius.all(
            Radius.circular(10),
          ),
        ),
        focusedBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.grey, width: 1.2),
          borderRadius: BorderRadius.all(
            Radius.circular(10),
          ),
        ),
        hintText: hintText,
        hintStyle: textStyleFont().copyWith(
          fontSize: 16,
          color: Colors.grey.shade500,
        ),
      ),
    );
  }
}
