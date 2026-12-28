/// How long a pop-up message stays on screen: at least 5 seconds, more for
/// longer texts (about 12 characters a second) and never above 15.
Duration messageDuration(String message) =>
    Duration(seconds: (message.length / 12).ceil().clamp(5, 15));
