import 'package:flutter/material.dart';
import 'app_theme.dart';

enum CarMode { manual, gps }

/// Mode selector styled like the two large mode tiles in the RoboCar concept.
/// Selecting a mode does not activate it; activation stays explicit and separate.
class ModeCard extends StatelessWidget {
  final CarMode current;
  final CarMode? activeMode;
  final bool connected;
  final bool latched;
  final ValueChanged<CarMode> onChanged;
  final ValueChanged<CarMode> onActivate;

  const ModeCard({
    super.key,
    required this.current,
    required this.activeMode,
    required this.connected,
    this.latched = false,
    required this.onChanged,
    required this.onActivate,
  });

  Widget _activateButton(CarMode m, String label, String activeLabel) {
    final on = activeMode == m;
    final needsRearm = latched && on;
    return SizedBox(
      height: 42,
      child: ElevatedButton.icon(
        onPressed: connected && (!on || latched) ? () => onActivate(m) : null,
        icon: Icon(needsRearm ? Icons.restart_alt_rounded : on ? Icons.check_circle_rounded : Icons.power_settings_new_rounded, size: 17),
        label: Text(needsRearm ? 'RE-ARM ' + (m == CarMode.manual ? 'MANUAL' : 'GPS') : on ? activeLabel : label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: .3, fontSize: 11)),
        style: ElevatedButton.styleFrom(
          backgroundColor: on ? AppTheme.greenBg : AppTheme.blue,
          foregroundColor: on ? AppTheme.green : Colors.white,
          disabledBackgroundColor: on ? AppTheme.greenBg : AppTheme.bgDeep,
          disabledForegroundColor: on ? AppTheme.green : AppTheme.textMuted,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: on ? AppTheme.greenBorder : AppTheme.borderBlue),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _ModeTile(
                title: 'Manual Mode',
                subtitle: 'Control the car directly',
                icon: Icons.gamepad_rounded,
                selected: current == CarMode.manual,
                active: activeMode == CarMode.manual,
                onTap: () => onChanged(CarMode.manual),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ModeTile(
                title: 'GPS Mode',
                subtitle: 'Navigate to a destination',
                icon: Icons.location_on_rounded,
                selected: current == CarMode.gps,
                active: activeMode == CarMode.gps,
                onTap: () => onChanged(CarMode.gps),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Row(children: [
          Expanded(child: _activateButton(CarMode.manual, 'ACTIVATE MANUAL', 'MANUAL ACTIVE')),
          const SizedBox(width: 10),
          Expanded(child: _activateButton(CarMode.gps, 'ACTIVATE GPS AUTO', 'GPS AUTO ACTIVE')),
        ]),
      ],
    );
  }
}

class _ModeTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final bool active;
  final VoidCallback onTap;

  const _ModeTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final border = selected ? AppTheme.cyan : AppTheme.borderBlue;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 83),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(colors: [Color(0xFFB3500A), Color(0xFFF47B20)], begin: Alignment.topLeft, end: Alignment.bottomRight)
                : const LinearGradient(colors: [Color(0xFF1D1A16), Color(0xFF121110)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: border, width: selected ? 1.6 : .8),
            boxShadow: selected
                ? [BoxShadow(color: AppTheme.blue.withOpacity(.20), blurRadius: 14, spreadRadius: 1)]
                : const [],
          ),
          child: Row(
            children: [
              Icon(icon, size: 28, color: selected ? Colors.white : AppTheme.blueLight),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.textPrimary)),
                    const SizedBox(height: 3),
                    Text(active ? 'ACTIVE' : subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, height: 1.15, color: active ? AppTheme.green : AppTheme.blueLight)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
