import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/glass_action_sheet.dart';
import '../data/campus_service_repository.dart';

const _campusLocations = <String>[
  'Block A',
  'Block B',
  'Block C',
  'Library',
  'Cafeteria',
  'Sports area',
  'Campus road / parking',
  'Outdoor / common area',
  'Other campus location',
];

class CampusMaintenanceWorkflow extends ConsumerStatefulWidget {
  const CampusMaintenanceWorkflow({super.key, required this.isStaff});

  final bool isStaff;

  @override
  ConsumerState<CampusMaintenanceWorkflow> createState() =>
      _CampusMaintenanceWorkflowState();
}

class _CampusMaintenanceWorkflowState
    extends ConsumerState<CampusMaintenanceWorkflow> {
  final _location = TextEditingController();
  final _description = TextEditingController();
  String? _locationCategory;
  Uint8List? _photoBytes;
  String? _photoName;
  bool _loading = true;
  bool _submitting = false;
  String? _mutatingId;
  int _loadGeneration = 0;
  String? _error;
  List<MaintenanceRequestItem> _requests = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _location.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!widget.isStaff) ...[
        DropdownButtonFormField<String>(
          initialValue: _locationCategory,
          isExpanded: true,
          items: _campusLocations
              .map(
                (value) => DropdownMenuItem(value: value, child: Text(value)),
              )
              .toList(),
          onChanged: _submitting
              ? null
              : (value) => setState(() => _locationCategory = value),
          decoration: const InputDecoration(
            labelText: 'Campus area',
            hintText: 'Choose the nearest campus area',
            prefixIcon: Icon(Icons.location_on_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _location,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Exact location',
            hintText: 'Example: Level 2 corridor or near east gate',
            prefixIcon: Icon(Icons.near_me_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _description,
          minLines: 3,
          maxLines: 6,
          maxLength: 1200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'What needs attention?',
            hintText: 'Describe the issue for the facilities team.',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 12),
        if (_photoBytes == null)
          OutlinedButton.icon(
            onPressed: _submitting ? null : _choosePhoto,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Add a photo'),
          )
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(AppPrimitives.radiusLarge),
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.memory(_photoBytes!, fit: BoxFit.cover),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton.filled(
                    tooltip: 'Remove photo',
                    onPressed: _submitting
                        ? null
                        : () => setState(() {
                            _photoBytes = null;
                            _photoName = null;
                          }),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: const Icon(Icons.send_rounded),
            label: Text(_submitting ? 'Sending…' : 'Send maintenance report'),
          ),
        ),
        const SizedBox(height: 28),
      ],
      Row(
        children: [
          Expanded(
            child: Text(
              widget.isStaff ? 'Maintenance requests' : 'My reports',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            tooltip: 'Refresh requests',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_error != null) ...[
        Text(
          _error!,
          key: const Key('maintenance-error'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 10),
      ],
      if (!widget.isStaff)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text(
            'Reports can be edited or deleted before facilities work begins.',
          ),
        ),
      if (_loading)
        const Center(child: CircularProgressIndicator.adaptive())
      else if (_requests.isEmpty)
        const _EmptyRequests()
      else
        for (final request in _requests) ...[
          _RequestCard(
            request: request,
            repository: ref.read(campusServiceRepositoryProvider)!,
            isStaff: widget.isStaff,
            onStatusChanged: (status) => _changeStatus(request.id, status),
            busy: _mutatingId != null,
            onEdit:
                widget.isStaff ||
                    request.status != 'submitted' ||
                    _mutatingId != null
                ? null
                : () => _editRequest(request),
            onDelete:
                widget.isStaff ||
                    request.status != 'submitted' ||
                    _mutatingId != null
                ? null
                : () => _deleteRequest(request),
          ),
          const SizedBox(height: 12),
        ],
    ],
  );

  Future<void> _load() async {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await repository.maintenanceRequests();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _requests = values;
        _loading = false;
      });
    } catch (error) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loading = false;
          _error = _errorMessage(error);
        });
      }
    }
  }

  Future<void> _choosePhoto() async {
    await showGlassActionSheet(
      context: context,
      title: 'Issue photo',
      message: 'Add a clear photo to help the facilities team.',
      actions: [
        GlassAction(
          label: 'Choose from Photos',
          icon: Icons.photo_library_outlined,
          onSelected: () => _pickPhoto(ImageSource.gallery),
        ),
        GlassAction(
          label: 'Take a photo',
          icon: Icons.photo_camera_outlined,
          onSelected: () => _pickPhoto(ImageSource.camera),
        ),
      ],
    );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 82,
      requestFullMetadata: false,
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _photoBytes = bytes;
      _photoName = file.name;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_locationCategory == null ||
        _location.text.trim().length < 2 ||
        _description.text.trim().length < 3) {
      setState(
        () => _error = 'Choose a campus area, enter the exact location, and describe the issue.',
      );
      return;
    }
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      String? path;
      if (_photoBytes != null) {
        final extension = _photoName?.contains('.') == true
            ? _photoName!.split('.').last
            : 'jpg';
        path = await repository.uploadMaintenancePhoto(
          bytes: _photoBytes!,
          extension: extension,
        );
      }
      await repository.createMaintenanceRequest(
        location: _locationValue(_locationCategory!, _location.text),
        description: _description.text,
        photoPath: path,
      );
      _location.clear();
      _description.clear();
      if (!mounted) return;
      setState(() {
        _photoBytes = null;
        _photoName = null;
        _locationCategory = null;
        _submitting = false;
      });
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Maintenance report sent.')),
        );
      }
    } on CampusServiceFailure catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _changeStatus(String id, String status) async {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    try {
      await repository.updateMaintenanceStatus(id: id, status: status);
      await _load();
    } on CampusServiceFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  String _locationValue(String category, String detail) =>
      '$category · ${detail.trim()}';

  ({String category, String detail}) _splitLocation(String value) {
    final parts = value.split(' · ');
    final category = _campusLocations.contains(parts.first)
        ? parts.first
        : 'Other campus location';
    final detail = parts.length > 1 ? parts.sublist(1).join(' · ') : value;
    return (category: category, detail: detail);
  }

  Future<void> _editRequest(MaintenanceRequestItem request) async {
    if (_mutatingId != null) return;
    if (request.status != 'submitted') {
      setState(() => _error = 'Only submitted reports can be edited.');
      return;
    }
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    final parsed = _splitLocation(request.location);
    setState(() {
      _mutatingId = request.id;
      _error = null;
    });
    try {
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _EditReportSheet(
          category: parsed.category,
          detail: parsed.detail,
          description: request.description,
          onSave: (location, description) =>
              repository.updateMaintenanceRequest(
                id: request.id,
                location: location,
                description: description,
                photoPath: request.photoPath,
              ),
        ),
      );
      if (saved == true && mounted) await _load();
    } finally {
      if (mounted) setState(() => _mutatingId = null);
    }
  }

  Future<void> _deleteRequest(MaintenanceRequestItem request) async {
    if (_mutatingId != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete report?'),
        content: const Text(
          'This submitted maintenance report will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _mutatingId = request.id;
      _error = null;
    });
    ++_loadGeneration;
    try {
      await repository.deleteMaintenanceRequest(request.id);
      if (!mounted) return;
      setState(
        () => _requests = _requests
            .where((item) => item.id != request.id)
            .toList(),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maintenance report deleted.')),
      );
      // Do not resurrect a deleted row if the following refresh fails.
      await _load();
    } catch (error) {
      if (mounted) {
        setState(() => _error = _errorMessage(error));
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_error!)));
      }
    } finally {
      if (mounted) setState(() => _mutatingId = null);
    }
  }

  String _errorMessage(Object error) => error is CampusServiceFailure
      ? error.message
      : 'The report could not be updated. Refresh and try again.';
}

class _EditReportSheet extends StatefulWidget {
  const _EditReportSheet({
    required this.category,
    required this.detail,
    required this.description,
    required this.onSave,
  });
  final Future<void> Function(String, String) onSave;
  final String category;
  final String detail;
  final String description;
  @override
  State<_EditReportSheet> createState() => _EditReportSheetState();
}

class _EditReportSheetState extends State<_EditReportSheet> {
  late String _category;
  late TextEditingController _detail;
  late TextEditingController _description;
  String? _error;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    _category = widget.category;
    _detail = TextEditingController(text: widget.detail);
    _description = TextEditingController(text: widget.description);
  }

  @override
  void dispose() {
    _detail.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      20,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 20,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Edit report', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _category,
          isExpanded: true,
          items: _campusLocations
              .map(
                (value) => DropdownMenuItem(value: value, child: Text(value)),
              )
              .toList(),
          onChanged: _saving
              ? null
              : (value) {
                  if (value != null) setState(() => _category = value);
                },
          decoration: const InputDecoration(labelText: 'Campus area'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _detail,
          enabled: !_saving,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Exact location'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _description,
          enabled: !_saving,
          minLines: 3,
          maxLines: 6,
          maxLength: 1200,
          decoration: const InputDecoration(labelText: 'Issue description'),
        ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  if (_detail.text.trim().length < 2 ||
                      _description.text.trim().length < 3) {
                    setState(
                      () => _error = 'Enter the exact location and a description of at least 3 characters.',
                    );
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  try {
                    await widget.onSave(
                      '$_category · ${_detail.text.trim()}',
                      _description.text.trim(),
                    );
                    if (context.mounted) Navigator.pop(context, true);
                  } catch (error) {
                    if (mounted) {
                      setState(() {
                        _saving = false;
                        _error = error is CampusServiceFailure ? error.message : 'The report could not be saved. Your changes have been kept. Try again.';
                      });
                    }
                  }
                },
          child: Text(_saving ? 'Saving…' : 'Save changes'),
        ),
      ],
    ),
  );
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.repository,
    required this.isStaff,
    required this.onStatusChanged,
    this.onEdit,
    this.onDelete,
    this.busy = false,
  });

  final MaintenanceRequestItem request;
  final CampusServiceRepository repository;
  final bool isStaff;
  final ValueChanged<String> onStatusChanged;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool busy;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.build_outlined),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  request.location,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              _StatusChip(status: request.status),
              if (onEdit != null || onDelete != null)
                PopupMenuButton<String>(
                  tooltip: 'Report actions',
                  onSelected: (value) {
                    if (value == 'edit') onEdit?.call();
                    if (value == 'delete') onDelete?.call();
                  },
                  itemBuilder: (context) => [
                    if (onEdit != null)
                      const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    if (onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(request.description),
          if (request.photoPath != null) ...[
            const SizedBox(height: 12),
            FutureBuilder<String?>(
              future: repository.maintenancePhotoUrl(request.photoPath),
              builder: (context, snapshot) => snapshot.data == null
                  ? const SizedBox.shrink()
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.network(
                        snapshot.data!,
                        height: 160,
                        fit: BoxFit.cover,
                      ),
                    ),
            ),
          ],
          if (isStaff) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: request.status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: const [
                DropdownMenuItem(value: 'submitted', child: Text('Submitted')),
                DropdownMenuItem(value: 'assigned', child: Text('Assigned')),
                DropdownMenuItem(value: 'progress', child: Text('In progress')),
                DropdownMenuItem(value: 'resolved', child: Text('Resolved')),
              ],
              onChanged: busy
                  ? null
                  : (value) {
                      if (value != null && value != request.status) {
                        onStatusChanged(value);
                      }
                    },
            ),
          ],
        ],
      ),
    ),
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final resolved = status == 'resolved';
    final color = resolved
        ? context.appTokens.positive
        : Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests();

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(
            Icons.task_alt_rounded,
            size: 36,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 8),
          const Text('No maintenance requests yet.'),
        ],
      ),
    ),
  );
}
