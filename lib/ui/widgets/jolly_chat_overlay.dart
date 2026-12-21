import 'package:flutter/material.dart';
import 'package:jolly/jolly/jolly_orb.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/theme/jolly_theme.dart';

class JollyChatOverlay extends StatefulWidget {
  const JollyChatOverlay({super.key, required this.controller});

  final JollyController controller;

  @override
  State<JollyChatOverlay> createState() => _JollyChatOverlayState();
}

class _JollyChatOverlayState extends State<JollyChatOverlay> {
  final TextEditingController _inputCtrl = TextEditingController();

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) return;
    _inputCtrl.clear();
    await widget.controller.submitCommand(text);
  }

  Future<void> _promptYoutubeUrl() async {
    final urlCtrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: JollyColors.surface,
        title: const Text('Paste YouTube URL'),
        content: TextField(
          controller: urlCtrl,
          autofocus: true,
          style: const TextStyle(color: JollyColors.textPrimary),
          decoration: const InputDecoration(
            hintText: 'https://youtube.com/watch?v=...',
            hintStyle: TextStyle(color: JollyColors.textMuted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: JollyColors.lime,
              foregroundColor: JollyColors.bg,
            ),
            onPressed: () => Navigator.pop(ctx, urlCtrl.text.trim()),
            child: const Text('Check'),
          ),
        ],
      ),
    );
    if (res != null && res.isNotEmpty) {
      await widget.controller.handleSharedOrPastedUrl(res);
    }
  }

  String _statusLabel(JollyState s) => switch (s) {
        JollyState.listening => 'Listening • Offline',
        JollyState.thinking => 'Thinking • Offline',
        JollyState.speaking => 'Speaking • Offline',
        JollyState.hi => 'Hi! • Offline',
        JollyState.error => 'Try again • Offline',
        JollyState.idle => 'Idle • Offline',
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        return Material(
          color: JollyColors.bg.withValues(alpha: 0.96),
          child: SafeArea(
            child: Column(
              children: [
                // Top controls
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'Paste YouTube URL',
                        icon: const Icon(Icons.link_rounded, color: JollyColors.textSecondary),
                        onPressed: _promptYoutubeUrl,
                      ),
                      GestureDetector(
                        onTap: () {
                          widget.controller.closeChat();
                          Navigator.of(context).pop();
                        },
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: JollyColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: JollyColors.border),
                          ),
                          child: const Icon(Icons.close_rounded,
                              color: JollyColors.textPrimary, size: 20),
                        ),
                      ),
                    ],
                  ),
                ),
                // Large 3D Jolly orb
                JollyOrb(
                  state: widget.controller.jollyState,
                  audioLevel: widget.controller.audioLevel,
                  size: 164,
                  onTap: widget.controller.startVoiceCapture,
                ),
                const Text(
                  'Jolly',
                  style: TextStyle(
                    color: JollyColors.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: widget.controller.jollyState == JollyState.error
                            ? JollyColors.danger
                            : JollyColors.lime,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _statusLabel(widget.controller.jollyState),
                      style: const TextStyle(
                        color: JollyColors.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Ephemeral chat feed
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    itemCount: widget.controller.chatMessages.length,
                    itemBuilder: (context, idx) {
                      final msg = widget.controller.chatMessages[idx];
                      if (msg.isUser) {
                        return Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12, left: 48),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: JollyColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: JollyColors.border),
                            ),
                            child: Text(
                              msg.text,
                              style: const TextStyle(
                                color: JollyColors.textPrimary,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                        );
                      }
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12, right: 36),
                          decoration: BoxDecoration(
                            color: JollyColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: JollyColors.border),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 3.5,
                                  decoration: const BoxDecoration(
                                    color: JollyColors.lime,
                                    borderRadius: BorderRadius.only(
                                      topLeft: Radius.circular(14),
                                      bottomLeft: Radius.circular(14),
                                    ),
                                  ),
                                ),
                                Flexible(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          msg.text,
                                          style: const TextStyle(
                                            color: JollyColors.textPrimary,
                                            fontSize: 14.5,
                                            height: 1.35,
                                          ),
                                        ),
                                        if (msg.isConfirmation &&
                                            widget.controller.pendingDownload != null) ...[
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              FilledButton(
                                                style: FilledButton.styleFrom(
                                                  backgroundColor: JollyColors.lime,
                                                  foregroundColor: JollyColors.bg,
                                                  visualDensity: VisualDensity.compact,
                                                ),
                                                onPressed: () => widget.controller
                                                    .confirmPendingDownload(true),
                                                child: const Text('Yes, Download'),
                                              ),
                                              const SizedBox(width: 8),
                                              OutlinedButton(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor:
                                                      JollyColors.textSecondary,
                                                  side: const BorderSide(
                                                      color: JollyColors.border),
                                                  visualDensity: VisualDensity.compact,
                                                ),
                                                onPressed: () => widget.controller
                                                    .confirmPendingDownload(false),
                                                child: const Text('No'),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'No chat history saved • Offline',
                    style: TextStyle(color: JollyColors.textMuted, fontSize: 12),
                  ),
                ),
                // Bottom input bar
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: JollyColors.surface,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: JollyColors.border),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.mic_none_rounded,
                            color: JollyColors.textSecondary),
                        onPressed: widget.controller.startVoiceCapture,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _inputCtrl,
                          style: const TextStyle(color: JollyColors.textPrimary),
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: 'Type a command or ask Jolly...',
                            hintStyle: TextStyle(color: JollyColors.textMuted),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _send,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            color: JollyColors.lime,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.send_rounded,
                            color: JollyColors.bg,
                            size: 20,
                          ),
                        ),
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
