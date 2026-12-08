import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Illustration distante d'un contenu publié (campagne, leçon, alerte
/// sanitaire), reprise des colonnes `image_url` de la base.
///
/// L'URL est facultative : vide, invalide ou injoignable, la carte garde sa
/// mise en page grâce à un gabarit de repli.
class RemoteImage extends StatelessWidget {
  const RemoteImage({
    super.key,
    required this.url,
    this.height = 140,
    this.icon = Icons.image_outlined,
  });

  final String url;
  final double height;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        url,
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder:
            (BuildContext context, Object error, StackTrace? stackTrace) =>
                Container(
                  height: height,
                  width: double.infinity,
                  color: const Color(0xFFF4F0ED),
                  child: Icon(icon, color: const Color(0xFFB3A7A0), size: 26),
                ),
        loadingBuilder:
            (
              BuildContext context,
              Widget child,
              ImageChunkEvent? progress,
            ) => progress == null
            ? child
            : Container(
                height: height,
                width: double.infinity,
                color: const Color(0xFFF4F0ED),
                child: const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: hemoraGreen,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
