#!/usr/bin/env python3
"""Write the interface icons to assets/ui/icons as SVG.

Every icon is drawn on a 24-unit grid with the same round 2-unit stroke in paper
(#F3E8CE). Godot tints them with modulate where a control needs ink or brass.
"""

import os

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "ui", "icons")
STROKE = 'fill="none" stroke="#F3E8CE" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"'
FILL = 'fill="#F3E8CE"'

ICONS = {
    "build": f'''<path {STROKE} d="M4 20 L13 11"/><path {STROKE} d="M10.5 6.5 L15 2.5 L21.5 9 L17.5 13.5 Z"/><path {STROKE} d="M13.5 4.5 L19.5 10.5"/>''',
    "production": f'''<circle {STROKE} cx="12" cy="12" r="3.2"/><path {STROKE} d="M12 2.5 V5.5 M12 18.5 V21.5 M2.5 12 H5.5 M18.5 12 H21.5 M5.3 5.3 L7.4 7.4 M16.6 16.6 L18.7 18.7 M5.3 18.7 L7.4 16.6 M16.6 7.4 L18.7 5.3"/><circle {STROKE} cx="12" cy="12" r="6.6"/>''',
    "orders": f'''<path {STROKE} d="M6 3.5 H15.5 L19 7 V20.5 H6 Z"/><path {STROKE} d="M15 3.5 V7.5 H19"/><path {STROKE} d="M9 11 H16 M9 14.5 H16 M9 18 H13"/>''',
    "stock": f'''<path {STROKE} d="M3.5 9 L12 5 L20.5 9 V18 L12 22 L3.5 18 Z"/><path {STROKE} d="M3.5 9 L12 13 L20.5 9 M12 13 V22"/><path {STROKE} d="M7.7 7 L16.3 11"/>''',
    "valley": f'''<path {STROKE} d="M2.5 19.5 L9 9 L13 15 L16 11 L21.5 19.5 Z"/><path {STROKE} d="M16 4 V8.5 M16 4 L20 5.5 L16 7"/>''',
    "workers": f'''<circle {STROKE} cx="12" cy="7.5" r="3.5"/><path {STROKE} d="M5 20.5 C5 15 8 13 12 13 C16 13 19 15 19 20.5"/>''',
    "hire": f'''<circle {STROKE} cx="10" cy="7.5" r="3.5"/><path {STROKE} d="M3 20.5 C3 15 6 13 10 13 C12.5 13 14.5 13.8 15.6 15.5"/><path {STROKE} d="M19 14 V21 M15.5 17.5 H22.5"/>''',
    "train": f'''<path {STROKE} d="M4 17 V9 H11 V6 H15 V17 Z"/><path {STROKE} d="M15 11 H19.5 V17 H15"/><circle {STROKE} cx="7.5" cy="19" r="1.8"/><circle {STROKE} cx="13" cy="19" r="1.8"/><path {STROKE} d="M6 9 V5.5 M2.5 20.5 H21.5"/>''',
    "rotate_left": f'''<path {STROKE} d="M12 12.5 L18.5 15.75 L12 19 L5.5 15.75 Z"/><path {STROKE} d="M19.5 11 A8 5.5 0 0 0 4.5 10.5"/><path {STROKE} d="M2.6 7.4 L4.5 10.7 L7.9 9.4"/>''',
    "rotate_right": f'''<path {STROKE} d="M12 12.5 L18.5 15.75 L12 19 L5.5 15.75 Z"/><path {STROKE} d="M4.5 11 A8 5.5 0 0 1 19.5 10.5"/><path {STROKE} d="M21.4 7.4 L19.5 10.7 L16.1 9.4"/>''',
    "pause": f'''<rect {FILL} x="6" y="5" width="4" height="14" rx="1"/><rect {FILL} x="14" y="5" width="4" height="14" rx="1"/>''',
    "play": f'''<path {FILL} d="M7 4.5 L19.5 12 L7 19.5 Z"/>''',
    "menu": f'''<path {STROKE} d="M4 7 H20 M4 12 H20 M4 17 H20"/>''',
    "close": f'''<path {STROKE} d="M6 6 L18 18 M18 6 L6 18"/>''',
    "plus": f'''<path {STROKE} d="M12 5 V19 M5 12 H19"/>''',
    "minus": f'''<path {STROKE} d="M5 12 H19"/>''',
    "upgrade": f'''<path {STROKE} d="M12 20 V5 M6 11 L12 5 L18 11"/><path {STROKE} d="M5 21 H19"/>''',
    "check": f'''<path {STROKE} d="M5 12.5 L10 17.5 L19 6.5"/>''',
    "lock": f'''<rect {STROKE} x="5.5" y="10.5" width="13" height="10" rx="1.5"/><path {STROKE} d="M8.5 10.5 V7.5 A3.5 3.5 0 0 1 15.5 7.5 V10.5"/>''',
    "locate": f'''<circle {STROKE} cx="12" cy="12" r="6"/><circle {FILL} cx="12" cy="12" r="2"/><path {STROKE} d="M12 2.5 V5.5 M12 18.5 V21.5 M2.5 12 H5.5 M18.5 12 H21.5"/>''',
    "chevron": f'''<path {STROKE} d="M9 5 L16 12 L9 19"/>''',
    "warning": f'''<path {STROKE} d="M12 3.5 L21.5 20 H2.5 Z"/><path {STROKE} d="M12 9.5 V14"/><circle {FILL} cx="12" cy="17" r="1.2"/>''',
    "clock": f'''<circle {STROKE} cx="12" cy="12" r="8.5"/><path {STROKE} d="M12 7 V12 L15.5 14"/>''',
    "coin": f'''<circle {STROKE} cx="12" cy="12" r="8.5"/><path {STROKE} d="M14.8 9 C14 7.8 10 7.4 9.6 9.4 C9.2 11.6 14.8 11.2 14.6 14 C14.4 16.4 10 16.4 9 15"/><path {STROKE} d="M12 5.8 V7.6 M12 16.4 V18.2"/>''',
    "house": f'''<path {STROKE} d="M3.5 11.5 L12 4 L20.5 11.5"/><path {STROKE} d="M6 9.5 V20 H18 V9.5"/><path {STROKE} d="M10 20 V14.5 H14 V20"/>''',
    "bridge": f'''<path {STROKE} d="M2 15 H22"/><path {STROKE} d="M4 15 L7 9 H17 L20 15 M7 9 L10 15 L13 9 L16 15"/><path {STROKE} d="M6 15 V20 M18 15 V20"/>''',
    "wagon": f'''<path {STROKE} d="M3 9.5 H21 V15.5 H3 Z"/><circle {STROKE} cx="7" cy="18" r="1.8"/><circle {STROKE} cx="17" cy="18" r="1.8"/><path {STROKE} d="M1.5 20.5 H22.5"/>''',
    "demolish": f'''<path {STROKE} d="M5 7 H19 M9 7 V4.5 H15 V7 M7 7 L8 20 H16 L17 7"/><path {STROKE} d="M10.5 10.5 V16.5 M13.5 10.5 V16.5"/>''',
    "goal": f'''<path {STROKE} d="M6 21 V3.5"/><path {STROKE} d="M6 4.5 H18 L15.5 8.5 L18 12.5 H6"/>''',
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, body in ICONS.items():
        svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="72" height="72" viewBox="0 0 24 24">{body}</svg>\n'
        with open(os.path.join(OUT, name + ".svg"), "w") as handle:
            handle.write(svg)
    print(f"wrote {len(ICONS)} icons")


if __name__ == "__main__":
    main()
