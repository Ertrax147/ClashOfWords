import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_motion.dart';
import '../theme/rarity_colors.dart';
import 'gradient_button.dart';
import 'game_ui.dart';
import 'touch_hover.dart';

/// Piezas visuales compartidas por las secciones del panel del profesor:
/// aparición escalonada, tarjetas con efecto al pasar el mouse, encabezados
/// de sección y ventanas con entrada animada.
///
/// Todas respetan "quitar animaciones" del sistema ([AppMotion.reduced]) y
/// ninguna repite su animación sola: así no mantienen la pantalla ocupada.

/// Color de una [Rarity] en el panel (franja, chip y brillo).
Color rarityColor(Rarity rarity) => rarityAccent(rarity);

/// Hace aparecer a [child] con un fundido y un leve deslizamiento hacia
/// arriba, una sola vez, como las cartas que se reparten al empezar una
/// partida.
///
/// [index] escalona la entrada de los elementos de una lista (40 ms por
/// posición, hasta 12); desde ahí, todos entran juntos para no hacer esperar
/// a quien se desplaza por una lista larga.
class Entrance extends StatefulWidget {
  /// Crea la aparición sobre [child].
  const Entrance({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = const Offset(0, 0.12),
  });

  /// Elemento que aparece.
  final Widget child;

  /// Posición del elemento en su lista; retrasa su entrada.
  final int index;

  /// Desplazamiento inicial, como fracción del tamaño de [child].
  final Offset offset;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  static const _step = Duration(milliseconds: 40);
  static const _maxSteps = 12;

  late final AnimationController _controller;
  late final Animation<double> _curve;
  bool _started = false;

  Duration get _delay => _step * widget.index.clamp(0, _maxSteps);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _delay + AppMotion.enter + AppMotion.quick,
    );
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        _delay.inMicroseconds / _controller.duration!.inMicroseconds,
        1,
        curve: AppMotion.enterCurve,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(
      position: Tween<Offset>(
        begin: widget.offset,
        end: Offset.zero,
      ).animate(_curve),
      child: widget.child,
    ),
  );
}

/// Ventana que entra con un fundido y un pequeño "salto" de escala, como las
/// ventanas emergentes de los menús de un juego.
class PopIn extends StatelessWidget {
  /// Crea la entrada sobre [child].
  const PopIn({super.key, required this.child});

  /// Ventana (normalmente un `AlertDialog`).
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themed = Theme(
      data: theme.copyWith(
        dialogTheme: theme.dialogTheme.copyWith(
          backgroundColor: const Color(0xFF1C1830),
          shape: bevelShape(
            cut: 16,
            line: gold.withValues(alpha: 0.7),
            width: 2,
          ),
          titleTextStyle: theme.textTheme.titleLarge,
        ),
      ),
      child: child,
    );
    if (AppMotion.reduced(context)) return themed;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.enter,
      curve: Curves.easeOutBack,
      child: themed,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0, 1),
        child: Transform.scale(
          scale: 0.92 + 0.08 * value,
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }
}

/// Número que sube desde cero hasta [value] al aparecer, como los marcadores
/// de fin de partida.
class CountUp extends StatelessWidget {
  /// Crea el contador. [format] arma el texto a partir del valor en curso.
  const CountUp({
    super.key,
    required this.value,
    this.style,
    this.format = _plain,
  });

  /// Valor final.
  final int value;

  /// Estilo del texto.
  final TextStyle? style;

  /// Convierte el valor en el texto que se ve.
  final String Function(int value) format;

  static String _plain(int value) => '$value';

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return Text(format(value), style: style);
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, current, _) => Text(format(current), style: style),
    );
  }
}

/// Tarjeta de lista con borde que se enciende, sombra de color y un leve
/// levantamiento al pasar el mouse o enfocarla con el teclado.
///
/// El [child] va sobre un [Material] transparente, así que los `ListTile`,
/// interruptores y botones de adentro siguen pintando sus efectos.
class HoverCard extends StatefulWidget {
  /// Crea la tarjeta con su [child].
  const HoverCard({
    super.key,
    required this.child,
    this.accent = AppColors.accent,
    this.selected = false,
    this.dimmed = false,
    this.padding = EdgeInsets.zero,
    this.radius = AppRadius.control + 2,
  });

  /// Contenido.
  final Widget child;

  /// Color del borde y del brillo al pasar el mouse.
  final Color accent;

  /// Si es la opción elegida: queda con el borde y el fondo encendidos.
  final bool selected;

  /// Si se ve atenuada (por ejemplo, una carta desactivada).
  final bool dimmed;

  /// Margen interior.
  final EdgeInsetsGeometry padding;

  /// Radio de las esquinas.
  final double radius;

  @override
  State<HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<HoverCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final lit = _hovered || _focused || widget.selected;
    final duration = AppMotion.of(context, AppMotion.quick);
    final shape = bevelShape(
      cut: 10,
      width: lit ? 2 : 1.5,
      line: Color.lerp(
        const Color(0xFF4B3C7A),
        widget.selected ? gold : widget.accent,
        lit ? 0.9 : 0,
      ),
    );
    final card = AnimatedContainer(
      duration: duration,
      curve: AppMotion.curve,
      decoration: ShapeDecoration(
        shape: shape,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(
              const Color(0xFF26213D),
              widget.accent,
              widget.selected ? 0.3 : (lit ? 0.14 : 0),
            )!,
            const Color(0xFF1A1630),
          ],
        ),
        shadows: [
          BoxShadow(
            color: widget.accent.withValues(alpha: lit ? 0.32 : 0),
            blurRadius: lit ? 20 : 0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      // Con el dedo se enciende mientras se toca.
      child: TouchHover(
        onActive: (value) => setState(() => _hovered = value),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (value) => setState(() => _focused = value),
          child: Opacity(
            opacity: widget.dimmed ? 0.6 : 1,
            child: AnimatedSlide(
              duration: duration,
              curve: AppMotion.curve,
              offset: _hovered && !widget.selected
                  ? const Offset(0.004, -0.02)
                  : Offset.zero,
              child: card,
            ),
          ),
        ),
      ),
    );
  }
}

/// Encabezado de una sección: ícono en un cuadro con degradado, título,
/// una línea de apoyo y las acciones a la derecha.
class SectionHeader extends StatelessWidget {
  /// Crea el encabezado de [title].
  const SectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });

  /// Ícono de la sección.
  final IconData icon;

  /// Nombre de la sección.
  final String title;

  /// Línea de apoyo bajo el título.
  final String? subtitle;

  /// Botones y datos a la derecha.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Medallion(icon: icon, size: 54),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        shadows: [
                          Shadow(
                            color: AppColors.accent.withValues(alpha: 0.9),
                            blurRadius: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: gold,
                        letterSpacing: 0.4,
                      ),
                    ),
                ],
              ),
            ),
            for (final action in actions) ...[
              const SizedBox(width: AppSpacing.md),
              action,
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        const GoldRule(),
      ],
    );
  }
}

/// Botón principal del panel: el de degradado naranjo del menú del
/// estudiante, con ícono y texto, del ancho de su contenido.
class PanelButton extends StatelessWidget {
  /// Crea el botón.
  const PanelButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.style = GradientButtonStyle.primary,
  });

  /// Acción al tocarlo.
  final VoidCallback? onPressed;

  /// Texto.
  final String label;

  /// Ícono antes del texto.
  final IconData? icon;

  /// Colores del botón.
  final GradientButtonStyle style;

  @override
  Widget build(BuildContext context) => GradientButton(
    onPressed: onPressed,
    expand: false,
    style: style,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20),
          const SizedBox(width: AppSpacing.sm),
        ],
        Text(label),
      ],
    ),
  );
}

/// Píldora con un texto corto de color (rarity, tipo, estado...).
class TagChip extends StatelessWidget {
  /// Crea la píldora con [label] en el color [color].
  const TagChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  /// Texto.
  final String label;

  /// Color del texto, del borde y del fondo tenue.
  final Color color;

  /// Ícono antes del texto.
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      border: Border.all(color: color.withValues(alpha: 0.55)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
      ],
    ),
  );
}

/// Barra de progreso que se llena al aparecer, en degradado.
class MeterBar extends StatelessWidget {
  /// Crea la barra con [fraction] entre 0 y 1.
  const MeterBar({
    super.key,
    required this.fraction,
    this.colors = const [AppColors.accent, AppColors.magenta],
    this.height = 8,
  });

  /// Cuánto de la barra está lleno.
  final double fraction;

  /// Degradado del relleno.
  final List<Color> colors;

  /// Alto de la barra.
  final double height;

  @override
  Widget build(BuildContext context) {
    final target = fraction.clamp(0, 1).toDouble();
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: Container(
          height: height,
          color: AppColors.input,
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: target),
            duration: AppMotion.of(context, const Duration(milliseconds: 700)),
            curve: Curves.easeOutCubic,
            builder: (_, value, _) => FractionallySizedBox(
              widthFactor: value,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors),
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Título de una ventana del panel: ícono en un cuadro con degradado y el
/// texto, para usar como `title` de un `AlertDialog`.
class DialogTitle extends StatelessWidget {
  /// Crea el título.
  const DialogTitle({super.key, required this.icon, required this.text});

  /// Ícono de la ventana.
  final IconData icon;

  /// Texto del título.
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Medallion(icon: icon, size: 42),
      const SizedBox(width: AppSpacing.md),
      Expanded(child: Text(text)),
    ],
  );
}

/// Carta que se inclina con el mouse o el dedo y se activa con Enter o
/// Espacio: la base
/// de las grillas de cartas del álbum, el catálogo y el Deck Builder.
class TiltCardButton extends StatelessWidget {
  /// Crea el botón sobre [child]; [onActivate] corre con un toque lo maneje
  /// el propio [child] o no.
  const TiltCardButton({
    super.key,
    required this.child,
    required this.onActivate,
    this.glow = AppColors.accent,
    this.radius = 12,
    this.shiny = false,
    this.idleGlow = 0.18,
    this.glare = true,
  });

  /// La carta.
  final Widget child;

  /// Acción de Enter o Espacio.
  final VoidCallback onActivate;

  /// Color del resplandor (el de su Rarity).
  final Color glow;

  /// Radio de las esquinas de la carta.
  final double radius;

  /// Si lleva reflejo holográfico (épicas y legendarias).
  final bool shiny;

  /// Resplandor en reposo, de 0 a 1.
  final double idleGlow;

  /// Si muestra el reflejo blanco que sigue al puntero.
  final bool glare;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    mouseCursor: SystemMouseCursors.click,
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          onActivate();
          return null;
        },
      ),
    },
    child: TiltCard(
      glow: glow,
      radius: radius,
      holo: shiny,
      glare: glare,
      idleGlow: idleGlow,
      child: child,
    ),
  );
}

/// Brillo en reposo de una carta según su Rarity: las comunes quedan planas
/// y las raras brillan.
double idleGlowOf(Rarity? rarity) => switch (rarity) {
  Rarity.common => 0,
  Rarity.uncommon => 0.14,
  Rarity.rare => 0.5,
  Rarity.epic || Rarity.legendary || null => 0.6,
};

/// Filtro de Rarity: un punto de color, el nombre y, si se da, cuántas hay.
class RarityChip extends StatelessWidget {
  /// Crea el filtro.
  const RarityChip({
    super.key,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
    this.progress,
  });

  /// Nombre de la Rarity.
  final String label;

  /// Color del punto y del borde.
  final Color color;

  /// Avance opcional, por ejemplo "3/40".
  final String? progress;

  /// Si es el filtro elegido.
  final bool selected;

  /// Acción al tocarlo.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: progress == null ? label : '$label $progress',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.quick),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.22) : AppColors.input,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected ? color : color.withValues(alpha: 0.35),
              width: selected ? 2 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.4),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(label, style: theme.textTheme.labelLarge),
              if (progress != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Text(
                  progress!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
