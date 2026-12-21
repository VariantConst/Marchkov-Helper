import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../widgets/shuttle_theme.dart' show argb32;

/// Original two-ink illustration. Keep the artwork local to this screen and
/// derive the paint from the same theme as the boarding pass.
class ShuttleArt extends StatelessWidget {
  const ShuttleArt({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    String hex(Color c) =>
        '#${argb32(c).toRadixString(16).padLeft(8, '0').substring(2)}';
    final ink = hex(scheme.onSurface);
    final paint = hex(scheme.primary);
    final paper = hex(scheme.surface);
    final glass = hex(Color.lerp(scheme.primary, scheme.onSurface, .68)!);
    return SvgPicture.string('''
<svg viewBox="0 0 320 150" xmlns="http://www.w3.org/2000/svg" fill="none">
  <circle cx="229" cy="50" r="32" fill="$paint" fill-opacity=".09"/>
  <g stroke="$paint" opacity=".36" stroke-linejoin="round" stroke-linecap="round" stroke-width="1.4">
    <path d="M14 47h11q6-11 16 0h9m62-12h11q7-15 17 0h30m18 12h15m52-16h9q5-8 11 0h14"/>
    <path d="M66 80V63l-9-2q13-3 21-10q9 7 21 10l-9 2v17
       M68 57v-5l-9-2q12-3 19-9q8 6 19 9l-9 2v5
       M69 46v-4l-8-2q11-3 17-9q6 6 17 9l-8 2v4
       M71 36v-4l-7-2q9-2 14-9q5 7 14 9l-7 2v4m-7-15V10"/>
    <path d="M11 121V90h14V77h21v23h22m180-9h19v-8h18v22h20v16M17 96v9m14-20h3m4 0h3m-10 7h3m4 0h3M273 89h6m-6 6h6"/>
    <path d="M28 119v-9m-8-1q4-21 8-21t8 21zM280 120v-8m-9 0q5-22 9-22t9 22zm18 9v-6m-6 0q3-16 6-16t6 16z" fill="$paper"/>
    <path d="M8 121h303M26 128h95m147 0h31m-184 11h100" />
  </g>
  <ellipse cx="156" cy="130" rx="116" ry="4.5" fill="$ink" fill-opacity=".09"/>
  <path d="M97 66l5-6h64l10 6m18 1v-4h21v4" fill="$paint"/>
  <path d="M52 76q0-11 13-11h155q16 0 21 6t12 28l1 22q0 4-7 4H57q-5 0-5-5z" fill="$paper" stroke="$glass" stroke-width="2"/>
  <path d="M53 76q0-10 12-10h155q15 0 20 6t12 26H53z" fill="$glass"/>
  <path d="M60 75h132m12 0h27M83 74v24m29-24v24m29-24v24m29-24v24m25-26v26m21-26v26" stroke="$paper" stroke-opacity=".55" stroke-width="1.5"/>
  <path d="M61 82h132m25 0h26" stroke="$paper" stroke-opacity=".3" stroke-width="1"/>
  <path d="M100 76h10L94 96H84zm53 0h6l-15 20h-7zm22 0h16l-14 20h-18zm70 0h8l-12 20h-6z" fill="$paper" opacity=".22"/>
  <path d="M53 100h167l24 6h9v14q0 4-6 4H56q-3 0-3-4z" fill="$paint"/>
  <path d="M53 112h42l40-10m-82 15h56l52-14" stroke="$paper" stroke-opacity=".7" stroke-width="1.6"/>
  <rect x="121" y="75" width="21" height="46" rx="2" fill="$glass" stroke="$paper" stroke-width="1.4"/>
  <rect x="195" y="75" width="21" height="46" rx="2" fill="$glass" stroke="$paper" stroke-width="1.4"/>
  <path d="M131 76v44m75-44v44M237 107h12" stroke="$paper" stroke-width="1.3" stroke-opacity=".7"/>
  <path d="M245 113h9v4h-9l-4-4z" fill="$paper"/>
  <path d="M53 104v8" stroke="$paper" stroke-width="4"/>
  <path d="M245 83l10-3q3 0 3 3v9" stroke="$ink" stroke-width="2" stroke-linecap="round"/>
  <path d="M154 105h13l5 5-5 5h-13l5-5z" fill="$paper" opacity=".93"/>
  <g fill="$glass" stroke="$paper" stroke-width="2.2">
    <circle cx="87" cy="121" r="11"/><circle cx="230" cy="121" r="11"/>
  </g>
  <g fill="$paper">
    <circle cx="87" cy="121" r="4"/><circle cx="230" cy="121" r="4"/>
  </g>
</svg>''', width: width, excludeFromSemantics: true);
  }
}
