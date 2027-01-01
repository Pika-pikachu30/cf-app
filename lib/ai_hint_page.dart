import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'api_service.dart';
import 'theme/app_theme.dart';

class AiHintPage extends StatefulWidget {
  final Map<String, dynamic> problem;
  const AiHintPage({super.key, required this.problem});

  @override
  State<AiHintPage> createState() => _AiHintPageState();
}

class _AiHintPageState extends State<AiHintPage> {
  final TextEditingController _controller = TextEditingController();
  final List<Map<String, String>> _messages = [];
  bool _isTyping = false;
  final ScrollController _scrollController = ScrollController();
  String? _cachedTutorial;

  static const _hintChips = [
    "First hint",
    "Algorithm idea",
    "Edge cases",
  ];

  @override
  void initState() {
    super.initState();
    _addMessage(
      "ai",
      "Working on **${widget.problem['name']}**. Share your approach or pick a hint below.",
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _addMessage(String role, String text) {
    if (!mounted) return;
    setState(() {
      _messages.add({'role': role, 'text': text});
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? preset]) async {
    if (_isTyping) return;
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty) return;

    final List<Map<String, String>> history = _messages
        .map((m) => {
              'role': m['role'] == 'user' ? 'user' : 'model',
              'text': m['text'] ?? '',
            })
        .toList();

    if (preset == null) _controller.clear();
    _addMessage("user", text);
    setState(() => _isTyping = true);

    try {
      _cachedTutorial ??= await ApiService.getScrapedTutorial(
        widget.problem['contestId'],
        widget.problem['index'],
      );

      final response = await ApiService.getRealAiHint(
        problemName: widget.problem['name'],
        contestId: widget.problem['contestId'],
        index: widget.problem['index'],
        tags: widget.problem['tags'] ?? [],
        rating: (widget.problem['rating'] as num?)?.toInt() ?? 800,
        userQuery: text,
        previousChatHistory: history,
        tutorialContext: _cachedTutorial,
      );

      if (mounted) {
        setState(() => _isTyping = false);
        _addMessage("ai", response);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isTyping = false);
        _addMessage("ai",
            "I'm having trouble reaching the backend right now. Please try again.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("AI Hint Coach",
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            Text(
              "${widget.problem['contestId']}${widget.problem['index']} · ${widget.problem['name']}",
              style: const TextStyle(
                  color: AppTheme.textSecondary, fontSize: 13),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                final isUser = msg['role'] == 'user';
                return Align(
                  alignment:
                      isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(13),
                    constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.82),
                    decoration: BoxDecoration(
                      color: isUser ? AppTheme.accent : AppTheme.surface,
                      border: isUser ? null : Border.all(color: AppTheme.border),
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(14),
                        topRight: const Radius.circular(14),
                        bottomLeft: isUser
                            ? const Radius.circular(14)
                            : const Radius.circular(4),
                        bottomRight: isUser
                            ? const Radius.circular(4)
                            : const Radius.circular(14),
                      ),
                    ),
                    child: isUser
                        ? Text(msg['text']!,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                height: 1.45))
                        : MarkdownBody(
                            data: msg['text']!,
                            selectable: true,
                            styleSheet: MarkdownStyleSheet(
                              p: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontSize: 15.5,
                                  height: 1.55),
                              strong: const TextStyle(
                                  color: AppTheme.accentSoft,
                                  fontWeight: FontWeight.w700),
                              code: const TextStyle(
                                backgroundColor: AppTheme.bg,
                                fontFamily: AppTheme.fontMono,
                                fontSize: 14,
                                color: AppTheme.cyan,
                              ),
                            ),
                          ),
                  ),
                );
              },
            ),
          ),
          // Progressive Quick Hint Chips
          if (_messages.length <= 2 && !_isTyping)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: _hintChips
                    .map(
                      (c) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          label: Text(c,
                              style: const TextStyle(
                                  color: AppTheme.accentSoft,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600)),
                          backgroundColor: AppTheme.surface,
                          side: BorderSide(
                              color: AppTheme.accent.withValues(alpha: 0.4)),
                          onPressed: () => _sendMessage(c),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          if (_isTyping)
            const Padding(
              padding: EdgeInsets.only(left: 18, bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text("Coach is thinking...",
                    style:
                        TextStyle(color: AppTheme.textSecondary, fontSize: 14)),
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              border: Border(top: BorderSide(color: AppTheme.border)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      style: const TextStyle(
                          color: AppTheme.textPrimary, fontSize: 15.5),
                      decoration: InputDecoration(
                        hintText: "Share your idea or ask for a hint...",
                        hintStyle: const TextStyle(
                            color: AppTheme.textMuted, fontSize: 15),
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
                        filled: true,
                        fillColor: AppTheme.bg,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    height: 46,
                    width: 46,
                    decoration: BoxDecoration(
                      color: _isTyping ? AppTheme.surfaceAlt : AppTheme.accent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: IconButton(
                      onPressed: _isTyping ? null : _sendMessage,
                      icon: const Icon(Icons.send_rounded,
                          color: Colors.white, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
