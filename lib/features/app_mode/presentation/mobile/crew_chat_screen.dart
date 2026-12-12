import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/backend_providers.dart';
import '../../../../core/race_day_providers.dart';
import '../../../auth/data/auth_providers.dart';

class CrewChatScreen extends ConsumerStatefulWidget {
  const CrewChatScreen({super.key});

  @override
  ConsumerState<CrewChatScreen> createState() => _CrewChatScreenState();
}

class _CrewChatScreenState extends ConsumerState<CrewChatScreen> {
  final _msgController = TextEditingController();
  // The boat chat is keyed by the user's boat (profile boat, else the
  // fleet boat with their sail number). Read in build so it resolves
  // once the profile loads.
  String? _boatId;

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _msgController.text.trim();
    if (text.isEmpty || _boatId == null) return;

    final member = ref.read(currentUserProvider).value;
    final clubId = ref.read(currentClubIdProvider);
    if (clubId == null) return;

    await ref.read(chatRepositoryProvider).send(
          clubId,
          _boatId!,
          text,
          authorName: member?.displayName ?? 'Unknown',
        );

    _msgController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final memberAsync = ref.watch(myBoatIdProvider);
    _boatId = memberAsync.value;

    if (_boatId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Crew Chat')),
        body: memberAsync.isLoading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.forum_outlined,
                          size: 56, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      const Text(
                        'No boat chat yet',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "Crew Chat is shared by everyone on a boat. You'll "
                        'see it here once your profile has a boat and sail '
                        'number. Ask your skipper or a club admin to add it.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
              ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('Crew Chat — $_boatId')),
      body: Column(
        children: [
          Expanded(
            child: Builder(
              builder: (context) {
                final docs = [
                  ...?ref.watch(boatChatProvider(_boatId!)).value,
                ]..sort(
                    (a, b) => (b.createdAt ?? DateTime(0))
                        .compareTo(a.createdAt ?? DateTime(0)),
                  );
                if (docs.isEmpty) {
                  return const Center(
                    child: Text('No messages yet',
                        style: TextStyle(color: Colors.grey)),
                  );
                }

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(8),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final m = docs[i];
                    final text = m.text;
                    final author = m.authorName;
                    final ts = m.createdAt;
                    final isMe = m.authorId == ref.read(currentUidProvider);

                    return Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 3),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.75,
                        ),
                        decoration: BoxDecoration(
                          color: isMe
                              ? Colors.blue.shade100
                              : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isMe)
                              Text(author,
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue.shade800)),
                            Text(text),
                            if (ts != null)
                              Text(
                                DateFormat.jm().format(ts.toLocal()),
                                style: const TextStyle(
                                    fontSize: 10, color: Colors.grey),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          // Input bar
          SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                border: Border(
                    top: BorderSide(color: Colors.grey.shade300, width: 0.5)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgController,
                      decoration: const InputDecoration(
                        hintText: 'Message your crew...',
                        border: InputBorder.none,
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.send, color: Colors.blue),
                    onPressed: _send,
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
