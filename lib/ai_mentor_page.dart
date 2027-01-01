import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'api_service.dart';
import 'services/smooth_text_streamer.dart';
import 'theme/app_theme.dart';

class AiMentorPage extends StatefulWidget {
  final String handle;
  const AiMentorPage({super.key, required this.handle});

  @override
  State<AiMentorPage> createState() => _AiMentorPageState();
}

class _AiMentorPageState extends State<AiMentorPage> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<Map<String, String>> messages = [];
  bool loading = false;
  SmoothTextStreamer? _activeStreamer;
  int? _streamingIndex;

  static const _starterPrompts = [
    "Review my last 4 rounds",
    "What weak topics to practice?",
    "Build a 7-day plan",
  ];

  @override
  void dispose() {
    _activeStreamer?.dispose();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _clearChat() {
    _activeStreamer?.dispose();
    _activeStreamer = null;
    setState(() {
      messages.clear();
      loading = false;
      _streamingIndex = null;
    });
  }

  void _sendMessage([String? preset]) {
    if (loading) return;
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty) return;

    // Capture history BEFORE appending the new turn, preserving user/model roles
    final history = messages
        .where((m) => (m['text'] ?? '').trim().isNotEmpty)
        .map((m) => {
              "role": m['role'] == 'user' ? 'user' : 'model',
              "text": m['text'] ?? '',
            })
        .toList();

    setState(() {
      messages.add({"role": "user", "text": text});
      loading = true;
      _streamingIndex = null;
      if (preset == null) _controller.clear();
    });

    _scrollToBottom();

    _activeStreamer?.dispose();
    _activeStreamer = SmoothTextStreamer(
      onUpdate: (visible) {
        if (!mounted) return;
        setState(() {
          if (_streamingIndex == null) {
            messages.add({"role": "ai", "text": visible});
            _streamingIndex = messages.length - 1;
          } else {
            messages[_streamingIndex!]['text'] = visible;
          }
        });
        _scrollToBottom(instant: true);
      },
      onDone: (fullText) {
        if (!mounted) return;
        setState(() {
          final finalReply =
              fullText.isNotEmpty ? fullText : "Let's improve step by step.";
          if (_streamingIndex == null) {
            messages.add({"role": "ai", "text": finalReply});
          } else {
            messages[_streamingIndex!]['text'] = finalReply;
          }
          _streamingIndex = null;
          loading = false;
        });
        _scrollToBottom();
      },
      onError: (err) {
        if (!mounted) return;
        setState(() {
          if (_streamingIndex == null) {
            messages.add({"role": "ai", "text": err});
          }
          _streamingIndex = null;
          loading = false;
        });
        _scrollToBottom();
      },
    )..start(
        ApiService.streamChatWithAiMentor(
          handle: widget.handle,
          userMessage: text,
          previousChats: history,
        ),
      );
  }

  void _scrollToBottom({bool instant = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final maxExtent = _scrollController.position.maxScrollExtent;
      if (instant) {
        final dist = maxExtent - _scrollController.offset;
        if (dist < 140) {
          _scrollController.jumpTo(maxExtent);
        }
      } else {
        _scrollController.animateTo(
          maxExtent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("AI Mentor"),
        actions: [
          if (messages.isNotEmpty)
            IconButton(
              tooltip: "New chat",
              icon: const Icon(Icons.delete_sweep_outlined, size: 22),
              onPressed: _clearChat,
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: messages.isEmpty
                ? _buildEmptyChatState()
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    itemCount:
                        messages.length + (loading && _streamingIndex == null ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == messages.length) {
                        return _buildTypingBubble();
                      }
                      final msg = messages[i];
                      final isUser = msg['role'] == 'user';
                      final isStreamingThis = _streamingIndex == i;
                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          padding: const EdgeInsets.all(14),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.82,
                          ),
                          decoration: BoxDecoration(
                            color: isUser ? AppTheme.accent : AppTheme.surface,
                            border: isUser
                                ? null
                                : Border.all(color: AppTheme.border),
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: isUser
                                  ? const Radius.circular(16)
                                  : const Radius.circular(4),
                              bottomRight: isUser
                                  ? const Radius.circular(4)
                                  : const Radius.circular(16),
                            ),
                          ),
                          child: isUser
                              ? Text(
                                  msg['text']!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15.5,
                                    height: 1.45,
                                  ),
                                )
                              : MarkdownBody(
                                  data: isStreamingThis
                                      ? "${msg['text']!} ▍"
                                      : msg['text']!,
                                  selectable: !isStreamingThis,
                                  styleSheet: MarkdownStyleSheet(
                                    p: const TextStyle(
                                      color: AppTheme.textPrimary,
                                      fontSize: 15.5,
                                      height: 1.55,
                                    ),
                                    strong: const TextStyle(
                                      color: AppTheme.accentSoft,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    listBullet: const TextStyle(
                                        color: AppTheme.accentSoft,
                                        fontSize: 15.5),
                                    code: const TextStyle(
                                      color: AppTheme.cyan,
                                      backgroundColor: AppTheme.bg,
                                      fontFamily: AppTheme.fontMono,
                                      fontSize: 14,
                                    ),
                                    codeblockDecoration: BoxDecoration(
                                      color: AppTheme.bg,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                        ),
                      );
                    },
                  ),
          ),
          // Composer Bar (clear of floating bottom nav dock)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 94),
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              border: Border(top: BorderSide(color: AppTheme.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    style: const TextStyle(
                        color: AppTheme.textPrimary, fontSize: 15.5),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendMessage(),
                    decoration: InputDecoration(
                      hintText: "Ask your CP mentor...",
                      hintStyle: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 15),
                      filled: true,
                      fillColor: AppTheme.bg,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.accent),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  height: 46,
                  width: 46,
                  decoration: BoxDecoration(
                    color: loading ? AppTheme.surfaceAlt : AppTheme.accent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.send_rounded,
                        color: Colors.white, size: 20),
                    onPressed: loading ? null : _sendMessage,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyChatState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.psychology_rounded,
                size: 40, color: AppTheme.accentSoft),
          ),
          const SizedBox(height: 16),
          const Text(
            "Ask your CP Mentor",
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 24),
          ..._starterPrompts.map(
            (prompt) => AppCard(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              onTap: () => _sendMessage(prompt),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded,
                      size: 18, color: AppTheme.accentSoft),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      prompt,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_forward_rounded,
                      size: 18, color: AppTheme.textMuted),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppTheme.accent),
            ),
            SizedBox(width: 10),
            Text("Mentor is thinking...",
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 14)),
          ],
        ),
      ),
    );
  }
}
