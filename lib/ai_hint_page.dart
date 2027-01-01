import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'api_service.dart';
import 'services/smooth_text_streamer.dart';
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
  SmoothTextStreamer? _activeStreamer;
  int? _streamingIndex;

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
    _activeStreamer?.dispose();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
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

  void _addMessage(String role, String text) {
    if (!mounted) return;
    setState(() {
      _messages.add({'role': role, 'text': text});
    });
    _scrollToBottom();
  }

  Future<void> _sendMessage([String? preset]) async {
    if (_isTyping) return;
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty) return;

    final List<Map<String, String>> history = _messages
        .where((m) => (m['text'] ?? '').trim().isNotEmpty)
        .map((m) => {
              'role': m['role'] == 'user' ? 'user' : 'model',
              'text': m['text'] ?? '',
            })
        .toList();

    if (preset == null) _controller.clear();
    _addMessage("user", text);
    setState(() {
      _isTyping = true;
      _streamingIndex = null;
    });

    try {
      _cachedTutorial ??= await ApiService.getScrapedTutorial(
        widget.problem['contestId'],
        widget.problem['index'],
      );
      if (!mounted) return;

      _activeStreamer?.dispose();
      _activeStreamer = SmoothTextStreamer(
        onUpdate: (visible) {
          if (!mounted) return;
          setState(() {
            if (_streamingIndex == null) {
              _messages.add({'role': 'ai', 'text': visible});
              _streamingIndex = _messages.length - 1;
            } else {
              _messages[_streamingIndex!]['text'] = visible;
            }
          });
          _scrollToBottom(instant: true);
        },
        onDone: (fullText) {
          if (!mounted) return;
          setState(() {
            final reply = fullText.isNotEmpty
                ? fullText
                : "Try breaking the problem into smaller sub-tasks.";
            if (_streamingIndex == null) {
              _messages.add({'role': 'ai', 'text': reply});
            } else {
              _messages[_streamingIndex!]['text'] = reply;
            }
            _streamingIndex = null;
            _isTyping = false;
          });
          _scrollToBottom();
        },
        onError: (err) {
          if (!mounted) return;
          setState(() {
            if (_streamingIndex == null) {
              _messages.add({'role': 'ai', 'text': err});
            }
            _streamingIndex = null;
            _isTyping = false;
          });
          _scrollToBottom();
        },
      )..start(
          ApiService.streamAiHint(
            problemName: widget.problem['name'],
            contestId: widget.problem['contestId'],
            index: widget.problem['index'],
            tags: widget.problem['tags'] ?? [],
            rating: (widget.problem['rating'] as num?)?.toInt() ?? 800,
            userQuery: text,
            previousChatHistory: history,
            tutorialContext: _cachedTutorial,
          ),
        );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isTyping = false;
          _streamingIndex = null;
        });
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
                final isStreamingThis = _streamingIndex == index;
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
                            data: isStreamingThis
                                ? "${msg['text']!} ▍"
                                : msg['text']!,
                            selectable: !isStreamingThis,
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
          if (_isTyping && _streamingIndex == null)
            const Padding(
              padding: EdgeInsets.only(left: 18, bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppTheme.accent),
                    ),
                    SizedBox(width: 10),
                    Text("Coach is thinking...",
                        style: TextStyle(
                            color: AppTheme.textSecondary, fontSize: 14)),
                  ],
                ),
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
