enum AiRole { user, assistant }

class AiSource {
  const AiSource({required this.title, required this.url});

  final String title;
  final String url;
}

class AiActionResult {
  const AiActionResult({
    required this.toolName,
    required this.summary,
    this.success = true,
  });

  final String toolName;
  final String summary;
  final bool success;
}

class AiPendingAction {
  const AiPendingAction({
    required this.id,
    required this.toolName,
    required this.title,
    required this.detail,
    required this.args,
  });

  final String id;
  final String toolName;
  final String title;
  final String detail;
  final Map<String, dynamic> args;
}

class AiMessage {
  const AiMessage({
    required this.id,
    required this.role,
    required this.text,
    this.actions = const [],
    this.pendingActions = const [],
    this.sources = const [],
    this.isError = false,
    required this.timestamp,
  });

  final String id;
  final AiRole role;
  final String text;
  final List<AiActionResult> actions;
  final List<AiPendingAction> pendingActions;
  final List<AiSource> sources;
  final bool isError;
  final DateTime timestamp;

  AiMessage copyWith({
    String? text,
    List<AiActionResult>? actions,
    List<AiPendingAction>? pendingActions,
    List<AiSource>? sources,
    bool? isError,
  }) =>
      AiMessage(
        id: id,
        role: role,
        text: text ?? this.text,
        actions: actions ?? this.actions,
        pendingActions: pendingActions ?? this.pendingActions,
        sources: sources ?? this.sources,
        isError: isError ?? this.isError,
        timestamp: timestamp,
      );
}
