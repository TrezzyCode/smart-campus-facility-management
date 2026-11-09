import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../authentication/application/authentication_providers.dart';
import '../../authentication/data/authentication_repository.dart';
import '../../authentication/domain/campus_profile.dart';
import '../../../core/widgets/glass_action_sheet.dart';
import '../../../core/widgets/spring_pressable.dart';

class AccountWorkflow extends ConsumerStatefulWidget {
  const AccountWorkflow({
    super.key,
    required this.profile,
    required this.onChanged,
  });
  final CampusProfile profile;
  final ValueChanged<CampusProfile> onChanged;

  @override
  ConsumerState<AccountWorkflow> createState() => _AccountWorkflowState();
}

class _AccountWorkflowState extends ConsumerState<AccountWorkflow> {
  late final TextEditingController _name = TextEditingController(
    text: widget.profile.fullName,
  );
  late CampusProfile _profile = widget.profile;
  bool _saving = false;
  String? _error;
  int _avatarVersion = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(authenticationRepositoryProvider);
    final avatar = repository?.avatarUrl(_profile.avatarPath);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 52,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                foregroundImage: avatar == null
                    ? null
                    : NetworkImage('$avatar?v=$_avatarVersion'),
                child: avatar == null
                    ? Text(
                        _profile.fullName.characters.first.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    : null,
              ),
              Positioned(
                right: -4,
                bottom: -4,
                child: SpringPressable(
                  enabled: !_saving,
                  child: IconButton.filled(
                    tooltip: 'Choose profile photo',
                    onPressed: _saving ? null : _chooseAvatar,
                    icon: const Icon(Icons.photo_library_outlined),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Full name',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          initialValue: _profile.email,
          readOnly: true,
          decoration: const InputDecoration(
            labelText: 'Signed-in email',
            prefixIcon: Icon(Icons.mail_outline_rounded),
            helperText: 'Detected from your authenticated campus account.',
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveName,
          icon: const Icon(Icons.check_rounded),
          label: Text(_saving ? 'Saving…' : 'Save profile'),
        ),
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 12),
        Text(
          'Password',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Choose a new password for this signed-in campus account.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _saving ? null : _changePassword,
          icon: const Icon(Icons.lock_reset_rounded),
          label: const Text('Change password'),
        ),
      ],
    );
  }

  Future<void> _saveName() async {
    final repository = ref.read(authenticationRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await repository.updateProfile(fullName: _name.text);
      if (!mounted) return;
      setState(() {
        _profile = updated;
        _saving = false;
      });
      widget.onChanged(updated);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile updated.')));
    } on CampusAuthFailure catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _chooseAvatar() async {
    await showGlassActionSheet(
      context: context,
      title: 'Profile photo',
      message: 'Choose where your new avatar comes from.',
      actions: [
        GlassAction(
          label: 'Choose from Photos',
          icon: Icons.photo_library_outlined,
          onSelected: () => _pickAvatar(ImageSource.gallery),
        ),
        GlassAction(
          label: 'Take a photo',
          icon: Icons.photo_camera_outlined,
          onSelected: () => _pickAvatar(ImageSource.camera),
        ),
      ],
    );
  }

  Future<void> _pickAvatar(ImageSource source) async {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 86,
      requestFullMetadata: false,
    );
    if (file == null || !mounted) return;
    final repository = ref.read(authenticationRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final extension = file.name.contains('.')
          ? file.name.split('.').last
          : 'jpg';
      final updated = await repository.uploadAvatar(
        bytes: await file.readAsBytes(),
        extension: extension,
      );
      if (!mounted) return;
      setState(() {
        _profile = updated;
        _saving = false;
        _avatarVersion++;
      });
      widget.onChanged(updated);
    } on CampusAuthFailure catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _changePassword() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => const _ChangePasswordDialog(),
    );
    if (result == null || !mounted) return;
    final repository = ref.read(authenticationRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await repository.updateSignedInPassword(result);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated successfully.')),
      );
    } on CampusAuthFailure catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Change password'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _password,
          obscureText: _obscure,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(
            labelText: 'New password',
            suffixIcon: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirmation,
          obscureText: _obscure,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(labelText: 'Confirm new password'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Update password')),
    ],
  );

  void _submit() {
    if (_password.text.length < 8) {
      setState(() => _error = 'Use at least 8 characters.');
      return;
    }
    if (_password.text != _confirmation.text) {
      setState(() => _error = 'The passwords do not match.');
      return;
    }
    Navigator.of(context).pop(_password.text);
  }
}
