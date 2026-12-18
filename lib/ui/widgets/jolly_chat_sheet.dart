import 'package:flutter/material.dart';

import '../../core/theme/jolly_theme.dart';
import '../../voice/jolly_assistant_controller.dart';
import 'jolly_orb.dart';

class JollyChatSheet extends StatefulWidget {
  final JollyAssistantController assistant;

  const JollyChatSheet({super.key, required this.assistant});

  @override
  State<JollyChatSheet> createState() => _JollyChatSheetState();
}

class _JollyChatSheetState extends State<JollyChatSheet> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _send([String? override]) {
    final text = (override ?? _textController.text).trim();
    if (text.isEmpty) return;
    _textController.clear();
    widget.assistant.handleCommand(text);
    Future.delayed(const Duration(milliseconds: 120), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.assistant,
      builder: (context, _) {
        final pending = widget.assistant.pendingDownload;
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.72,
            decoration: const BoxDecoration(
              color: JollyTheme.background,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(top: BorderSide(color: JollyTheme.border)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: JollyTheme.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                  child: Row(
                    children: [
                      JollyOrb(
                        state: widget.assistant.orbState,
                        audioLevel: widget.assistant.audioLevel,
                        size: 56,
                        onTap: () => widget.assistant.triggerVoiceCapture(),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Jolly Offline Assistant',
                              style: TextStyle(
                                color: JollyTheme.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              widget.assistant.liveStatus,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: JollyTheme.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: JollyTheme.border, height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: widget.assistant.messages.length,
                    itemBuilder: (context, index) {
                      final msg = widget.assistant.messages[index];
                      return Align(
                        alignment: msg.isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          constraints: const BoxConstraints(maxWidth: 290),
                          decoration: BoxDecoration(
                            color: msg.isUser
                                ? JollyTheme.lime
                                : JollyTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(16),
                            border: msg.isUser
                                ? null
                                : Border.all(color: JollyTheme.border),
                          ),
                          child: Text(
                            msg.text,
                            style: TextStyle(
                              color: msg.isUser
                                  ? JollyTheme.background
                                  : JollyTheme.textPrimary,
                              fontWeight: msg.isUser
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (pending != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: JollyTheme.lime,
                              foregroundColor: JollyTheme.background,
                            ),
                            onPressed: () =>
                                widget.assistant.confirmPendingDownload(true),
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: const Text('Yes, Download'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () =>
                                widget.assistant.confirmPendingDownload(false),
                            child: const Text('No, Cancel'),
                          ),
                        ),
                      ],
                    ),
                  ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      'Turn on shuffle and skip',
                      'Increase volume',
                      'Pause',
                    ]
                        .map(
                          (chip) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ActionChip(
                              backgroundColor: JollyTheme.surface,
                              side: const BorderSide(color: JollyTheme.border),
                              label: Text(
                                chip,
                                style: const TextStyle(fontSize: 12),
                              ),
                              onPressed: () => _send(chip),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _textController,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: 'Ask Jolly (e.g. "play Glorious Purpose")',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: JollyTheme.lime,
                          foregroundColor: JollyTheme.background,
                        ),
                        onPressed: _send,
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
