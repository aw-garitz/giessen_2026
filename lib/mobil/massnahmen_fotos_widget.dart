import 'package:flutter/material.dart';
import 'package:giessen_app/views/massnahmen_foto_viewer.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

const _fotoBucket = 'massnahmen-fotos';
const _maxFotoGroesse = 10 * 1024 * 1024;

class MassnahmenFotosWidget extends StatefulWidget {
  const MassnahmenFotosWidget({
    super.key,
    required this.massnahmeId,
    required this.fotos,
  });

  final String massnahmeId;
  final List<String> fotos;

  @override
  State<MassnahmenFotosWidget> createState() => _MassnahmenFotosWidgetState();
}

class _MassnahmenFotosWidgetState extends State<MassnahmenFotosWidget> {
  final _supabase = Supabase.instance.client;
  final _picker = ImagePicker();
  late final List<String> _fotos;
  final Map<String, Future<String>> _fotoUrls = {};
  bool _isBusy = false;
  bool _isLoading = true;
  String? _ladeFehler;

  @override
  void initState() {
    super.initState();
    _fotos = List<String>.from(widget.fotos);
    for (final foto in _fotos) {
      _fotoUrls[foto] = _signierteUrl(foto);
    }
    _ladeAktuelleFotos();
  }

  Future<void> _ladeAktuelleFotos() async {
    try {
      final result = await _supabase
          .from('massnahmen')
          .select('fotos')
          .eq('id', widget.massnahmeId)
          .single();
      if (!mounted) return;

      final aktuelleFotos = List<String>.from(result['fotos'] ?? const []);
      setState(() {
        _fotos
          ..clear()
          ..addAll(aktuelleFotos);
        _fotoUrls
          ..clear()
          ..addEntries(
            aktuelleFotos.map((foto) => MapEntry(foto, _signierteUrl(foto))),
          );
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ladeFehler = 'Fotos konnten nicht geladen werden: $e';
        _isLoading = false;
      });
    }
  }

  Future<String> _signierteUrl(String pfad) {
    return _supabase.storage.from(_fotoBucket).createSignedUrl(pfad, 3600);
  }

  String? _mimeType(String name) {
    final extension = name.split('.').last.toLowerCase();
    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      _ => null,
    };
  }

  Future<void> _waehleFotos({required bool kamera}) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isBusy = true);
    try {
      final List<XFile> auswahl;
      if (kamera) {
        final foto = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
          maxWidth: 1920,
          maxHeight: 1920,
        );
        auswahl = foto == null ? [] : [foto];
      } else {
        auswahl = await _picker.pickMultiImage(
          imageQuality: 85,
          maxWidth: 1920,
          maxHeight: 1920,
        );
      }

      if (!mounted || auswahl.isEmpty) return;
      await _ladeHoch(auswahl);
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Fotos konnten nicht hinzugefügt werden: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _ladeHoch(List<XFile> auswahl) async {
    final storage = _supabase.storage.from(_fotoBucket);
    final hochgeladenePfade = <String>[];

    try {
      for (final foto in auswahl) {
        final mimeType = _mimeType(foto.name);
        if (mimeType == null) {
          throw Exception('Dateiformat nicht unterstützt: ${foto.name}');
        }

        final bytes = await foto.readAsBytes();
        if (bytes.length > _maxFotoGroesse) {
          throw Exception('${foto.name} ist größer als 10 MB.');
        }

        final extension = foto.name.split('.').last.toLowerCase();
        final pfad =
            'massnahmen/${widget.massnahmeId}/${const Uuid().v4()}.$extension';
        await storage.uploadBinary(
          pfad,
          bytes,
          fileOptions: FileOptions(contentType: mimeType),
        );
        hochgeladenePfade.add(pfad);
      }

      await _supabase
          .from('massnahmen')
          .update({
            'fotos': [..._fotos, ...hochgeladenePfade],
          })
          .eq('id', widget.massnahmeId);
    } catch (e) {
      if (hochgeladenePfade.isNotEmpty) {
        try {
          await storage.remove(hochgeladenePfade);
        } catch (cleanupError) {
          throw Exception(
            'Foto-Upload fehlgeschlagen ($e). Bereits hochgeladene Fotos '
            'konnten nicht aufgeräumt werden: $cleanupError',
          );
        }
      }
      rethrow;
    }

    if (!mounted) return;
    setState(() {
      _fotos.addAll(hochgeladenePfade);
      for (final pfad in hochgeladenePfade) {
        _fotoUrls[pfad] = _signierteUrl(pfad);
      }
    });
  }

  Future<void> _entferneFoto(String pfad) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isBusy = true);
    try {
      final neueFotos = _fotos.where((foto) => foto != pfad).toList();
      await _supabase
          .from('massnahmen')
          .update({'fotos': neueFotos})
          .eq('id', widget.massnahmeId);

      try {
        await _supabase.storage.from(_fotoBucket).remove([pfad]);
      } catch (e) {
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'Foto aus der Maßnahme entfernt, Datei konnte aber nicht '
                'gelöscht werden: $e',
              ),
            ),
          );
        }
      }

      if (mounted) {
        setState(() {
          _fotos
            ..clear()
            ..addAll(neueFotos);
          _fotoUrls.remove(pfad);
        });
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Foto konnte nicht entfernt werden: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Fotos (${_fotos.length})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (_isBusy || _isLoading) ...[
              const SizedBox(width: 10),
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
        if (_ladeFehler != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _ladeFehler!,
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          ),
        if (_fotos.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _fotos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final pfad = _fotos[index];
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: () => zeigeMassnahmenFotoViewer(
                        context: context,
                        fotoPfade: _fotos,
                        startIndex: index,
                      ),
                      child: FutureBuilder<String>(
                        future: _fotoUrls[pfad],
                        builder: (context, snapshot) => Container(
                          width: 76,
                          height: 76,
                          color: Colors.black12,
                          child: snapshot.hasData
                              ? Image.network(
                                  snapshot.data!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.broken_image_outlined,
                                  ),
                                )
                              : snapshot.hasError
                              ? const Icon(Icons.broken_image_outlined)
                              : const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: -8,
                      right: -8,
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                        ),
                        onPressed: _isBusy || _isLoading || _ladeFehler != null
                            ? null
                            : () => _entferneFoto(pfad),
                        icon: const Icon(
                          Icons.close,
                          size: 18,
                          color: Colors.red,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isBusy || _isLoading || _ladeFehler != null
                    ? null
                    : () => _waehleFotos(kamera: true),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Kamera'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isBusy || _isLoading || _ladeFehler != null
                    ? null
                    : () => _waehleFotos(kamera: false),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galerie'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
