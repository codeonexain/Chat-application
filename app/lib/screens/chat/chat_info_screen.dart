import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/conversation.dart';
import '../../models/group_member.dart';
import '../../services/chat_api.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';

class ChatInfoScreen extends StatefulWidget {
  const ChatInfoScreen({super.key, required this.conversation});

  final Conversation conversation;

  @override
  State<ChatInfoScreen> createState() => _ChatInfoScreenState();
}

class _ChatInfoScreenState extends State<ChatInfoScreen> {
  List<GroupMember> _members = [];
  List<String> _joinRequests = [];
  List<Map<String, dynamic>> _invites = [];
  final _email = TextEditingController();
  final _title = TextEditingController();
  final _description = TextEditingController();
  bool _loading = true;
  late bool _e2eeRequired;
  late bool _joinApproval;
  late String _myRole;

  @override
  void initState() {
    super.initState();
    _e2eeRequired = widget.conversation.e2eeRequired;
    _joinApproval = widget.conversation.joinApprovalRequired;
    _myRole = widget.conversation.memberRole;
    _title.text = widget.conversation.title;
    _description.text = widget.conversation.description;
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  bool get _canManage => _myRole == 'owner' || _myRole == 'admin';

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<ChatApi>();
    final me = context.read<AuthController>().user?.id;
    try {
      _members = await api.listMembers(widget.conversation.id);
      if (me != null) {
        for (final m in _members) {
          if (m.userId == me) _myRole = m.role;
        }
      }
      if (_canManage && widget.conversation.isGroup) {
        _joinRequests = await api.listJoinRequests(widget.conversation.id);
        _invites = await api.listInviteLinks(widget.conversation.id);
      } else {
        _joinRequests = [];
        _invites = [];
      }
    } catch (_) {
      _members = [];
      _joinRequests = [];
      _invites = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _add() async {
    final chat = context.read<ChatController>();
    final matches = await chat.api.discoverEmails([_email.text.trim()]);
    if (matches.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No user with that email')),
      );
      return;
    }
    await chat.api.addMember(
      widget.conversation.id,
      matches.first['user_id'] as String,
    );
    _email.clear();
    await _load();
  }

  Future<void> _saveGroup() async {
    final chat = context.read<ChatController>();
    await chat.api.updateGroup(
      widget.conversation.id,
      title: _title.text.trim(),
      description: _description.text.trim(),
      joinApprovalRequired: _joinApproval,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Group updated')),
    );
  }

  Future<void> _createInvite() async {
    final api = context.read<ChatApi>();
    final inv = await api.createInviteLink(widget.conversation.id);
    final token = inv['token'] as String? ?? '';
    await Clipboard.setData(ClipboardData(text: token));
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(token.isEmpty ? 'Invite created' : 'Token copied')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthController>().user?.id;
    final chat = context.read<ChatController>();
    final isGroup = widget.conversation.isGroup;

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Expanded(
                      child: Text(
                        widget.conversation.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    ListTile(
                      title: const Text('Disappearing messages'),
                      subtitle: const Text('Auto-delete after a timer'),
                      trailing: PopupMenuButton<int>(
                        onSelected: (s) => chat.setDisappearing(s),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 0, child: Text('Off')),
                          PopupMenuItem(value: 86400, child: Text('24 hours')),
                          PopupMenuItem(value: 604800, child: Text('7 days')),
                          PopupMenuItem(
                            value: 7776000,
                            child: Text('90 days'),
                          ),
                        ],
                        child: const Icon(Icons.timer_outlined),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.photo_library_outlined),
                      title: const Text('Clear media'),
                      subtitle: const Text('Hide media in this chat on this device'),
                      onTap: () async {
                        final n = await context
                            .read<ChatApi>()
                            .clearConversationMedia(widget.conversation.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Cleared $n media items')),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.sd_storage_outlined),
                      title: const Text('Storage used'),
                      onTap: () async {
                        final st = await context
                            .read<ChatApi>()
                            .conversationStorage(widget.conversation.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${st['message_count']} msgs · ${st['media_count']} media · ~${st['approx_bytes']} bytes',
                            ),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.wallpaper_outlined),
                      title: const Text('Chat theme'),
                      subtitle: const Text('Preset keys (not Meta AI themes)'),
                      onTap: () async {
                        final api = context.read<ChatApi>();
                        List<Map<String, dynamic>> presets = [];
                        try {
                          presets = await api.themePresets();
                        } catch (_) {}
                        if (!context.mounted) return;
                        final key = await showModalBottomSheet<String>(
                          context: context,
                          builder: (ctx) => SafeArea(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                if (presets.isEmpty)
                                  for (final k in [
                                    'default',
                                    'dusk',
                                    'paper',
                                    'ocean',
                                    'forest',
                                    'midnight',
                                    'coral',
                                    'slate',
                                  ])
                                    ListTile(
                                      title: Text(k),
                                      onTap: () => Navigator.pop(ctx, k),
                                    )
                                else
                                  ...presets.map(
                                    (p) => ListTile(
                                      title: Text(p['name'] as String? ?? p['key'] as String? ?? ''),
                                      subtitle: Text(
                                        '${p['key']} · ${p['pattern'] ?? ''}',
                                      ),
                                      trailing: Container(
                                        width: 18,
                                        height: 18,
                                        decoration: BoxDecoration(
                                          color: _parseHex(
                                            p['accent'] as String? ?? '',
                                          ),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      onTap: () => Navigator.pop(
                                        ctx,
                                        p['key'] as String?,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                        if (key == null) return;
                        try {
                          await api.applyThemePreset(
                            widget.conversation.id,
                            key,
                          );
                        } catch (_) {
                          await api.setTheme(
                            widget.conversation.id,
                            wallpaperKey: key,
                          );
                        }
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Theme: $key')),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: const Text('Advanced chat privacy'),
                      subtitle: const Text(
                        'Restricted: no export / linked / AI',
                      ),
                      onTap: () => _editPrivacy(context),
                    ),
                    ListTile(
                      leading: const Icon(Icons.ios_share_outlined),
                      title: const Text('Export chat'),
                      subtitle: const Text('JSON export (blocked if restricted)'),
                      onTap: () async {
                        final api = context.read<ChatApi>();
                        try {
                          final priv = await api.getConversationPrivacy(
                            widget.conversation.id,
                          );
                          if (priv['restricted'] == true ||
                              priv['block_export'] == true) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Export blocked by chat privacy'),
                              ),
                            );
                            return;
                          }
                          final exp =
                              await api.exportChat(widget.conversation.id);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Export ${exp['id']} ready'),
                            ),
                          );
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('$e')),
                          );
                        }
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.event_outlined),
                      title: const Text('Chat events'),
                      onTap: () async {
                        final api = context.read<ChatApi>();
                        final events =
                            await api.listConvEvents(widget.conversation.id);
                        if (!context.mounted) return;
                        await showModalBottomSheet<void>(
                          context: context,
                          builder: (ctx) => SafeArea(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                ListTile(
                                  title: const Text('Create event'),
                                  leading: const Icon(Icons.add),
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    await api.createConvEvent(
                                      conversationId: widget.conversation.id,
                                      title: 'Meetup',
                                      startsAt: DateTime.now()
                                          .add(const Duration(days: 1)),
                                    );
                                  },
                                ),
                                ...events.map(
                                  (e) => ListTile(
                                    title: Text(e['title'] as String? ?? ''),
                                    subtitle: Text(
                                      '${e['going_count'] ?? 0} going',
                                    ),
                                    trailing: TextButton(
                                      onPressed: () async {
                                        await api.rsvpConvEvent(
                                          widget.conversation.id,
                                          e['id'] as String,
                                          'going',
                                        );
                                      },
                                      child: const Text('Going'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    SwitchListTile(
                      title: const Text('End-to-end encryption'),
                      subtitle: Text(
                        _e2eeRequired
                            ? 'Required — plaintext sends rejected'
                            : 'Optional — encrypt when keys available',
                      ),
                      value: _e2eeRequired,
                      onChanged: (v) async {
                        await chat.setConversationE2ee(v);
                        if (mounted) setState(() => _e2eeRequired = v);
                      },
                    ),
                    if (isGroup && _canManage) ...[
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: Text(
                          'Group settings',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TextField(
                          controller: _title,
                          decoration: const InputDecoration(labelText: 'Title'),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TextField(
                          controller: _description,
                          decoration:
                              const InputDecoration(labelText: 'Description'),
                        ),
                      ),
                      SwitchListTile(
                        title: const Text('Join approval required'),
                        value: _joinApproval,
                        onChanged: (v) => setState(() => _joinApproval = v),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: FilledButton(
                          onPressed: _saveGroup,
                          child: const Text('Save group'),
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.link),
                        title: const Text('Create invite link'),
                        onTap: _createInvite,
                      ),
                      ..._invites.map((inv) {
                        final id = inv['id'] as String? ?? '';
                        final revoked = inv['revoked_at'] != null;
                        return ListTile(
                          dense: true,
                          title: Text(
                            revoked ? 'Revoked $id' : 'Invite $id',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: revoked
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.block),
                                  onPressed: () async {
                                    await context
                                        .read<ChatApi>()
                                        .revokeInviteLink(
                                          widget.conversation.id,
                                          id,
                                        );
                                    await _load();
                                  },
                                ),
                        );
                      }),
                      if (_joinRequests.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: Text(
                            'Join requests',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        ..._joinRequests.map(
                          (uid) => ListTile(
                            title: Text(uid),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.check),
                                  onPressed: () async {
                                    await context
                                        .read<ChatApi>()
                                        .resolveJoinRequest(
                                          widget.conversation.id,
                                          uid,
                                          approve: true,
                                        );
                                    await _load();
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () async {
                                    await context
                                        .read<ChatApi>()
                                        .resolveJoinRequest(
                                          widget.conversation.id,
                                          uid,
                                          approve: false,
                                        );
                                    await _load();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                    ListTile(
                      leading: const Icon(Icons.backup_outlined),
                      title: const Text('Upload encrypted key backup'),
                      subtitle: const Text('Passphrase-wrapped Signal store'),
                      onTap: () async {
                        final passphrase = await _askPassphrase(
                          context,
                          title: 'Backup passphrase',
                          confirm: true,
                        );
                        if (passphrase == null || passphrase.isEmpty) return;
                        await chat.uploadE2eeBackup(passphrase);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(chat.error ?? 'Backup uploaded'),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.restore_outlined),
                      title: const Text('Restore encrypted key backup'),
                      onTap: () async {
                        final passphrase = await _askPassphrase(
                          context,
                          title: 'Restore passphrase',
                        );
                        if (passphrase == null || passphrase.isEmpty) return;
                        final ok = await chat.restoreE2eeBackup(passphrase);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Backup restored'
                                  : (chat.error ?? 'Restore failed'),
                            ),
                          ),
                        );
                      },
                    ),
                    if (!isGroup && widget.conversation.peerUserId.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.block_outlined),
                        title: const Text('Block contact'),
                        onTap: () async {
                          await chat.api
                              .blockUser(widget.conversation.peerUserId);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Blocked')),
                          );
                        },
                      ),
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Text(
                        isGroup ? 'Members' : 'Participants',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else
                      ..._members.map((m) {
                        final mine = m.userId == me;
                        return ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: Text(mine ? 'You' : m.userId),
                          subtitle: Text(m.role),
                          trailing: isGroup && _canManage && !mine
                              ? PopupMenuButton<String>(
                                  onSelected: (action) async {
                                    final api = context.read<ChatApi>();
                                    switch (action) {
                                      case 'admin':
                                        await api.setMemberRole(
                                          widget.conversation.id,
                                          m.userId,
                                          'admin',
                                        );
                                      case 'member':
                                        await api.setMemberRole(
                                          widget.conversation.id,
                                          m.userId,
                                          'member',
                                        );
                                      case 'owner':
                                        await api.transferOwner(
                                          widget.conversation.id,
                                          m.userId,
                                        );
                                      case 'remove':
                                        await api.removeMember(
                                          widget.conversation.id,
                                          m.userId,
                                        );
                                    }
                                    await _load();
                                  },
                                  itemBuilder: (_) => [
                                    if (_myRole == 'owner') ...[
                                      const PopupMenuItem(
                                        value: 'admin',
                                        child: Text('Make admin'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'member',
                                        child: Text('Make member'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'owner',
                                        child: Text('Transfer ownership'),
                                      ),
                                    ],
                                    const PopupMenuItem(
                                      value: 'remove',
                                      child: Text('Remove'),
                                    ),
                                  ],
                                )
                              : null,
                        );
                      }),
                    if (isGroup)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _email,
                                decoration: const InputDecoration(
                                  hintText: 'Add by email',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _canManage ? _add : null,
                              child: const Text('Add'),
                            ),
                          ],
                        ),
                      ),
                    if (isGroup && me != null)
                      ListTile(
                        leading: const Icon(Icons.logout),
                        title: const Text('Leave group'),
                        onTap: () async {
                          await chat.api.removeMember(
                            widget.conversation.id,
                            me,
                          );
                          if (!context.mounted) return;
                          Navigator.pop(context);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _parseHex(String hex) {
    final h = hex.replaceAll('#', '');
    if (h.length < 6) return AppColors.signal;
    try {
      return Color(int.parse('FF$h', radix: 16));
    } catch (_) {
      return AppColors.signal;
    }
  }

  Future<void> _editPrivacy(BuildContext context) async {
    final api = context.read<ChatApi>();
    Map<String, dynamic> priv = {};
    try {
      priv = await api.getConversationPrivacy(widget.conversation.id);
    } catch (_) {}
    if (!context.mounted) return;
    var restricted = priv['restricted'] == true;
    var blockExport = priv['block_export'] == true;
    var blockLinked = priv['block_linked_devices'] == true;
    var disableAi = priv['disable_ai'] == true;
    var preventSave = priv['prevent_gallery_save'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: const Text('Chat privacy'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SwitchListTile(
                      title: const Text('Restricted chat'),
                      subtitle: const Text(
                        'Forces no export, no linked devices, no AI',
                      ),
                      value: restricted,
                      onChanged: (v) => setLocal(() {
                        restricted = v;
                        if (v) {
                          blockExport = true;
                          blockLinked = true;
                          disableAi = true;
                          preventSave = true;
                        }
                      }),
                    ),
                    SwitchListTile(
                      title: const Text('Block export'),
                      value: blockExport,
                      onChanged: restricted
                          ? null
                          : (v) => setLocal(() => blockExport = v),
                    ),
                    SwitchListTile(
                      title: const Text('Block linked devices'),
                      value: blockLinked,
                      onChanged: restricted
                          ? null
                          : (v) => setLocal(() => blockLinked = v),
                    ),
                    SwitchListTile(
                      title: const Text('Disable AI'),
                      value: disableAi,
                      onChanged: restricted
                          ? null
                          : (v) => setLocal(() => disableAi = v),
                    ),
                    SwitchListTile(
                      title: const Text('Prevent gallery save'),
                      value: preventSave,
                      onChanged: restricted
                          ? null
                          : (v) => setLocal(() => preventSave = v),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok != true || !context.mounted) return;
    await api.setConversationPrivacy(
      widget.conversation.id,
      restricted: restricted,
      blockExport: blockExport,
      blockLinkedDevices: blockLinked,
      disableAi: disableAi,
      preventGallerySave: preventSave,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          restricted ? 'Restricted chat on' : 'Privacy updated',
        ),
      ),
    );
  }

  Future<String?> _askPassphrase(
    BuildContext context, {
    required String title,
    bool confirm = false,
  }) async {
    final first = TextEditingController();
    final second = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: first,
                obscureText: true,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Passphrase'),
              ),
              if (confirm) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: second,
                  obscureText: true,
                  decoration:
                      const InputDecoration(hintText: 'Confirm passphrase'),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (confirm && first.text != second.text) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Passphrases do not match')),
                  );
                  return;
                }
                Navigator.pop(ctx, first.text);
              },
              child: const Text('Continue'),
            ),
          ],
        );
      },
    );
    first.dispose();
    second.dispose();
    return result;
  }
}
