import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../domain/models.dart';
import '../../state/providers.dart';
import 'outcome_picker.dart';

Future<void> showItemSheet(
  BuildContext context, {
  required String inspectionId,
  required ChecklistItem item,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 640),
  builder: (_) => ItemSheet(inspectionId: inspectionId, item: item),
);

/// Outcome, note and photos for one checklist item.
class ItemSheet extends ConsumerStatefulWidget {
  const ItemSheet({super.key, required this.inspectionId, required this.item});

  final String inspectionId;
  final ChecklistItem item;

  @override
  ConsumerState<ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<ItemSheet> {
  late final TextEditingController _note;
  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final i = ref.read(inspectionProvider(widget.inspectionId));
    _note = TextEditingController(text: i?.resultFor(widget.item.id).note);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _addPhoto(ImageSource source) async {
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 75,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    await ref
        .read(inspectionsProvider.notifier)
        .addPhoto(widget.inspectionId, widget.item.id, bytes);
  }

  @override
  Widget build(BuildContext context) {
    final inspection = ref.watch(inspectionProvider(widget.inspectionId));
    if (inspection == null) return const SizedBox.shrink();
    final result = inspection.resultFor(widget.item.id);
    final editable = inspection.isEditable;
    final notifier = ref.read(inspectionsProvider.notifier);
    final photos = ref.read(localDbProvider).photos;
    final isFail = result.outcome == ItemOutcome.fail;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.item.title,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (widget.item.hint.isNotEmpty)
              Text(
                widget.item.hint,
                style: TextStyle(color: Theme.of(context).colorScheme.outline),
              ),
            const SizedBox(height: 16),
            OutcomePicker(
              selected: result.outcome,
              enabled: editable,
              onSelected: (o) =>
                  notifier.setOutcome(widget.inspectionId, widget.item.id, o),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('note-field'),
              controller: _note,
              readOnly: !editable,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: isFail ? 'Note (required for a fail)' : 'Note',
                hintText: 'What did you find? Where exactly?',
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) =>
                  notifier.setNote(widget.inspectionId, widget.item.id, v),
            ),
            const SizedBox(height: 16),
            Text('Photos', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final id in result.photoIds)
                  _Thumb(
                    bytes: photos.get(id),
                    onRemove: editable
                        ? () => notifier.removePhoto(
                            widget.inspectionId,
                            widget.item.id,
                            id,
                          )
                        : null,
                  ),
                if (editable) ...[
                  if (kIsWeb)
                    _AddPhoto(
                      icon: Icons.add_photo_alternate_outlined,
                      label: 'Add photo',
                      onTap: () => _addPhoto(ImageSource.gallery),
                    )
                  else ...[
                    _AddPhoto(
                      icon: Icons.photo_camera_outlined,
                      label: 'Camera',
                      onTap: () => _addPhoto(ImageSource.camera),
                    ),
                    _AddPhoto(
                      icon: Icons.photo_library_outlined,
                      label: 'Gallery',
                      onTap: () => _addPhoto(ImageSource.gallery),
                    ),
                  ],
                ],
              ],
            ),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.bytes, this.onRemove});

  final Uint8List? bytes;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 88,
          height: 88,
          child: bytes == null
              ? const ColoredBox(
                  color: Colors.black12,
                  child: Icon(Icons.broken_image),
                )
              : Image.memory(bytes!, fit: BoxFit.cover),
        ),
      ),
      if (onRemove != null)
        Positioned(
          top: 2,
          right: 2,
          child: IconButton.filledTonal(
            tooltip: 'Remove photo',
            visualDensity: VisualDensity.compact,
            iconSize: 16,
            onPressed: onRemove,
            icon: const Icon(Icons.close),
          ),
        ),
    ],
  );
}

class _AddPhoto extends StatelessWidget {
  const _AddPhoto({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        width: 88,
        height: 88,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: scheme.primary),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 12, color: scheme.primary)),
          ],
        ),
      ),
    );
  }
}
