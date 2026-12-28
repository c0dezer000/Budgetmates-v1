import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'data/records.dart';
import 'format.dart';
import 'phone.dart';
import 'privacy.dart';
import 'style.dart';

/// The receipt photos of one entry. They never change the entry.
class Receipts extends StatefulWidget {
  final RecordStore store;
  final Phone phone;

  /// The entry new photos belong to.
  final String entry;

  /// False while the entry is still being written.
  final bool saved;

  /// The entry and the ones it corrects, whose photos still belong to it.
  final Set<String> entries;
  final Future<bool> Function(String title, String message, String button)
  confirm;
  const Receipts({
    required this.store,
    required this.phone,
    required this.entry,
    required this.entries,
    required this.confirm,
    this.saved = true,
    super.key,
  });
  @override
  State<Receipts> createState() => _ReceiptsState();
}

class _ReceiptsState extends State<Receipts> {
  List<String> ids = const [];
  final loaded = <String, Uint8List?>{};
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    run(load);
  }

  String get kept =>
      widget.saved ? 'The entry is kept.' : 'You can still save the entry.';

  Future<void> load() async {
    final next = await widget.store.photos(widget.entries);
    for (final id in next) {
      if (!loaded.containsKey(id)) loaded[id] = await widget.store.photo(id);
    }
    ids = next;
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    busy = true;
    error = null;
    if (mounted) setState(() {});
    try {
      await work();
    } catch (e) {
      error = e is RecordsProblem
          ? '${e.message}. $kept'
          : 'The photo could not be added. $kept';
    }
    busy = false;
    if (mounted) setState(() {});
  }

  Future<void> add({required bool camera}) => run(() async {
    try {
      for (final image in await widget.phone.pickPhotos(camera: camera)) {
        await widget.store.addPhoto(newId(), widget.entry, image);
      }
    } finally {
      // The camera and gallery leave copies that are not protected.
      await widget.store.clearTemp().catchError((_) {});
      await load();
    }
  });

  Future<void> open(String id) async {
    final remove = await Navigator.of(context).push<bool>(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => _Photo(
          loaded[id],
          () => widget.confirm(
            'Delete this photo?',
            widget.saved
                ? 'The entry stays. Backups you already saved still have the photo.'
                : 'What you typed stays.',
            'Delete',
          ),
        ),
      ),
    );
    if (remove != true) return;
    await run(() async {
      await widget.store.removePhoto(id);
      loaded.remove(id);
      await load();
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      space,
      heading('Receipt photos', size: 18),
      space,
      if (ids.isNotEmpty) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, id) in ids.indexed)
              Semantics(
                container: true,
                button: true,
                label: 'Receipt photo ${i + 1} of ${ids.length}',
                excludeSemantics: true,
                onTap: () => open(id),
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => open(id),
                    child: SizedBox.square(
                      dimension: 76,
                      child: _picture(loaded[id], small: true),
                    ),
                  ),
                ),
              ),
          ],
        ),
        space,
      ],
      if (error != null) ...[warning(context, error!), space],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (name, icon, camera) in const [
            ('Take photo', Icons.photo_camera_outlined, true),
            ('Choose photos', Icons.photo_library_outlined, false),
          ])
            OutlinedButton.icon(
              onPressed: busy ? null : () => add(camera: camera),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              icon: Icon(icon, size: 18),
              label: Text(name, style: const TextStyle(fontSize: 14)),
            ),
        ],
      ),
    ],
  );
}

Widget _picture(Uint8List? bytes, {bool small = false}) => bytes == null
    ? const Icon(Icons.broken_image_outlined)
    : Image.memory(
        bytes,
        fit: small ? BoxFit.cover : BoxFit.contain,
        // Keeps many small pictures light on memory.
        cacheWidth: small ? 240 : null,
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
      );

/// One photo on the whole screen. Closes with true when it should be deleted.
class _Photo extends StatelessWidget {
  final Uint8List? bytes;
  final Future<bool> Function() confirm;
  const _Photo(this.bytes, this.confirm);
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Expanded(child: heading('Receipt photo', size: 21)),
                circleButton(
                  context,
                  'Delete photo',
                  Icons.delete_outline_rounded,
                  () async {
                    if (await confirm() && context.mounted) {
                      Navigator.pop(context, true);
                    }
                  },
                ),
                const SizedBox(width: 8),
                circleButton(
                  context,
                  'Close photo',
                  Icons.close_rounded,
                  () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: InteractiveViewer(
              maxScale: 6,
              child: Center(child: _picture(bytes)),
            ),
          ),
        ],
      ),
    ),
  );
}
