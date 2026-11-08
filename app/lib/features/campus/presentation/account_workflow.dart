import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../authentication/application/authentication_providers.dart';
import '../../authentication/data/authentication_repository.dart';
import '../../authentication/domain/campus_profile.dart';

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
                child: IconButton.filled(
                  tooltip: 'Choose profile photo',
                  onPressed: _saving ? null : _chooseAvatar,
                  icon: const Icon(Icons.photo_library_outlined),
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
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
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
}

