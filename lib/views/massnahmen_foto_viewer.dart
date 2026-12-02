import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _fotoBucket = 'massnahmen-fotos';

Future<void> zeigeMassnahmenFotoViewer({
  required BuildContext context,
  required List<String> fotoPfade,
  required int startIndex,
}) async {
  if (fotoPfade.isEmpty) return;

  final fotoUrls = Future.wait(
    fotoPfade.map(
      (pfad) => Supabase.instance.client.storage
          .from(_fotoBucket)
          .createSignedUrl(pfad, 3600),
    ),
  );

  await showDialog<void>(
    context: context,
    useSafeArea: false,
    barrierColor: Colors.black,
    builder: (dialogContext) => FutureBuilder<List<String>>(
      future: fotoUrls,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: Stack(
              children: [
                Center(
                  child: Text(
                    'Foto konnte nicht geladen werden:\n${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                Positioned(
                  top: 24,
                  right: 12,
                  child: IconButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
          );
        }

        return _MassnahmenFotoViewer(
          fotoUrls: snapshot.data!,
          startIndex: startIndex.clamp(0, fotoPfade.length - 1).toInt(),
        );
      },
    ),
  );
}

class MassnahmenFotoMiniatur extends StatefulWidget {
  const MassnahmenFotoMiniatur({
    super.key,
    required this.fotoPfade,
    required this.index,
    this.size = 76,
  });

  final List<String> fotoPfade;
  final int index;
  final double size;

  @override
  State<MassnahmenFotoMiniatur> createState() => _MassnahmenFotoMiniaturState();
}

class _MassnahmenFotoMiniaturState extends State<MassnahmenFotoMiniatur> {
  late String _pfad;
  late Future<String> _fotoUrl;

  @override
  void initState() {
    super.initState();
    _pfad = widget.fotoPfade[widget.index];
    _fotoUrl = _signierteUrl(_pfad);
  }

  @override
  void didUpdateWidget(covariant MassnahmenFotoMiniatur oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pfad = widget.fotoPfade[widget.index];
    if (pfad != _pfad) {
      _pfad = pfad;
      _fotoUrl = _signierteUrl(pfad);
    }
  }

  Future<String> _signierteUrl(String pfad) => Supabase.instance.client.storage
      .from(_fotoBucket)
      .createSignedUrl(pfad, 3600);

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          onTap: () => zeigeMassnahmenFotoViewer(
            context: context,
            fotoPfade: widget.fotoPfade,
            startIndex: widget.index,
          ),
          child: FutureBuilder<String>(
            future: _fotoUrl,
            builder: (context, snapshot) => Container(
              width: widget.size,
              height: widget.size,
              color: Colors.black12,
              child: snapshot.hasError
                  ? const Icon(Icons.broken_image_outlined)
                  : snapshot.hasData
                  ? Image.network(
                      snapshot.data!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    )
                  : const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MassnahmenFotoViewer extends StatefulWidget {
  const _MassnahmenFotoViewer({
    required this.fotoUrls,
    required this.startIndex,
  });

  final List<String> fotoUrls;
  final int startIndex;

  @override
  State<_MassnahmenFotoViewer> createState() => _MassnahmenFotoViewerState();
}

class _MassnahmenFotoViewerState extends State<_MassnahmenFotoViewer> {
  late final PageController _pageController;
  late int _aktuellerIndex;

  @override
  void initState() {
    super.initState();
    _aktuellerIndex = widget.startIndex;
    _pageController = PageController(initialPage: _aktuellerIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.fotoUrls.length,
            onPageChanged: (index) => setState(() => _aktuellerIndex = index),
            itemBuilder: (context, index) => Center(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Image.network(
                  widget.fotoUrls[index],
                  width: size.width,
                  height: size.height,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) => const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 24,
            right: 12,
            child: IconButton(
              tooltip: 'Schließen',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close, color: Colors.white, size: 30),
            ),
          ),
          if (widget.fotoUrls.length > 1) ...[
            Positioned(
              top: 28,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Text(
                    '${_aktuellerIndex + 1} / ${widget.fotoUrls.length}',
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 12,
              top: size.height / 2 - 24,
              child: IconButton(
                tooltip: 'Vorheriges Foto',
                onPressed: _aktuellerIndex == 0
                    ? null
                    : () => _pageController.previousPage(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                      ),
                icon: const Icon(
                  Icons.chevron_left,
                  color: Colors.white,
                  size: 40,
                ),
              ),
            ),
            Positioned(
              right: 12,
              top: size.height / 2 - 24,
              child: IconButton(
                tooltip: 'Nächstes Foto',
                onPressed: _aktuellerIndex == widget.fotoUrls.length - 1
                    ? null
                    : () => _pageController.nextPage(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                      ),
                icon: const Icon(
                  Icons.chevron_right,
                  color: Colors.white,
                  size: 40,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
