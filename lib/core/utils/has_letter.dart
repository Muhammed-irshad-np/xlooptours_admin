/// True when [text] has at least one letter in any language, so "12345" is
/// not a name but "3M" and "شركة 5" are.
bool hasLetter(String? text) =>
    RegExp(r'\p{L}', unicode: true).hasMatch(text ?? '');
