import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'session.dart';
import 'theme.dart';

const _monospace = TextStyle(fontFamily: monospace, fontSize: 12, height: 1.4);

class RequestCard extends StatefulWidget {
  const RequestCard({super.key, required this.agentId, required this.request});

  final String agentId;
  final AgentRequest request;

  @override
  State<RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<RequestCard> {
  final _text = TextEditingController();
  late final List<Set<int>> _choices = switch (widget.request) {
    QuestionRequest(:final questions) => [for (final _ in questions) <int>{}],
    PermissionRequest() => const [],
  };
  bool _sending = false;
  bool _sent = false;
  int _page = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.mantle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: switch (widget.request) {
            _ when _sent => colors.surface0,
            QuestionRequest() => colors.indigo.withValues(alpha: 0.6),
            PermissionRequest() => colors.yellow.withValues(alpha: 0.6),
          },
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: switch (widget.request) {
          final PermissionRequest request => _permission(request),
          final QuestionRequest request => _question(request),
        },
      ),
    );
  }

  bool get _enabled => !_sending && !_sent && ZorgScope.of(context).reachable;

  List<Widget> _permission(PermissionRequest request) => [
    Row(
      children: [
        Icon(
          LucideIcons.circleHelp,
          size: 18,
          color: Catppuccin.of(context).yellow,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Allow ${request.tool}?',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
    if (request.summary.isNotEmpty) ...[
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Catppuccin.of(context).base,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(request.summary, style: _monospace),
      ),
    ],
    const SizedBox(height: 6),
    if (request.options.isEmpty)
      Text(
        'Zorg cannot read the choices of this request: answer it on the Mac, '
        'or stop the agent.',
        style: TextStyle(color: Catppuccin.of(context).subtext0),
      ),
    for (final (index, option) in request.options.indexed)
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: (index == 0 ? FilledButton.new : OutlinedButton.new)(
          onPressed: _enabled
              ? () => _answer(
                  (session) =>
                      session.answerPermission(widget.agentId, request, index),
                )
              : null,
          child: Text(option, textAlign: TextAlign.center),
        ),
      ),
    if (_sent) _sentLabel(),
  ];

  List<Widget> _question(QuestionRequest request) {
    final questions = request.questions;
    if (questions.length == 1) {
      return [
        ..._questionPage(request, 0),
        _ownWords(single: true),
        const SizedBox(height: 12),
        _answerButton(request),
      ];
    }
    return [
      _steps(questions),
      const SizedBox(height: 14),
      if (_page < questions.length) ...[
        ..._questionPage(request, _page),
        const SizedBox(height: 8),
        Row(
          children: [
            if (_page > 0) _back(),
            const Spacer(),
            OutlinedButton(
              onPressed: _enabled ? () => setState(() => _page++) : null,
              child: const Text('Next'),
            ),
          ],
        ),
      ] else ...[
        ..._review(questions),
        _ownWords(single: false),
        const SizedBox(height: 12),
        _answerButton(request),
        Align(alignment: Alignment.centerLeft, child: _back()),
      ],
    ];
  }

  Widget _steps(List<RequestQuestion> questions) {
    final colors = Catppuccin.of(context);
    Widget step(int page, String label, {bool done = false}) {
      final current = page == _page;
      return InkWell(
        onTap: _enabled ? () => setState(() => _page = page) : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: current ? colors.indigo.withValues(alpha: 0.18) : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: current ? colors.indigo : colors.surface1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (done) ...[
                Icon(LucideIcons.check, size: 14, color: colors.green),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: current ? colors.text : colors.subtext0,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (index, question) in questions.indexed)
          step(index, switch (question.header) {
            final header? when header.isNotEmpty => header,
            _ => 'Question ${index + 1}',
          }, done: _choices[index].isNotEmpty),
        step(questions.length, 'Review'),
      ],
    );
  }

  List<Widget> _questionPage(QuestionRequest request, int index) {
    final colors = Catppuccin.of(context);
    final question = request.questions[index];
    final paged = request.questions.length > 1;
    return [
      if (question.header case final header? when header.isNotEmpty && !paged)
        Text(
          header.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 0.8,
            color: colors.subtext0,
          ),
        ),
      Text(
        question.question,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 6),
      for (final (option, choice) in question.options.indexed)
        _OptionTile(
          option: choice,
          multi: question.multi,
          selected: _choices[index].contains(option),
          onTap: _enabled
              ? () => setState(() {
                  final selected = _choices[index];
                  if (question.multi) {
                    if (!selected.remove(option)) selected.add(option);
                  } else {
                    selected
                      ..clear()
                      ..add(option);
                    if (paged) _page = index + 1;
                  }
                })
              : null,
        ),
    ];
  }

  List<Widget> _review(List<RequestQuestion> questions) {
    final colors = Catppuccin.of(context);
    return [
      for (final (index, question) in questions.indexed) ...[
        Text(
          question.question,
          style: TextStyle(fontSize: 12, color: colors.subtext0),
        ),
        const SizedBox(height: 2),
        Text(
          _choices[index].isEmpty
              ? '—'
              : [
                  for (final option in _choices[index].toList()..sort())
                    question.options[option].label,
                ].join(', '),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
      ],
    ];
  }

  Widget _back() => TextButton.icon(
    onPressed: _enabled ? () => setState(() => _page--) : null,
    icon: const Icon(LucideIcons.chevronLeft, size: 16),
    label: const Text('Back'),
  );

  Widget _ownWords({required bool single}) {
    final style = DefaultTextStyle.of(context).style;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextField(
        controller: _text,
        enabled: _enabled,
        minLines: 1,
        maxLines: 4,
        style: style,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          hintText: single
              ? 'Or answer in your own words'
              : 'Or answer the unpicked questions in your own words',
          hintStyle: style.copyWith(color: Catppuccin.of(context).overlay0),
        ),
      ),
    );
  }

  Widget _answerButton(QuestionRequest request) {
    final text = _text.text.trim();
    final picked = _choices.where((choice) => choice.isNotEmpty).length;
    final ready = picked == _choices.length || text.isNotEmpty;
    if (_sent) return _sentLabel();
    return FilledButton(
      onPressed: _enabled && ready
          ? () => _answer(
              (session) => session.answerQuestion(
                widget.agentId,
                request,
                choices: picked == 0
                    ? null
                    : [for (final choice in _choices) choice.toList()..sort()],
                text: picked == _choices.length ? null : text,
              ),
            )
          : null,
      child: const Text('Answer'),
    );
  }

  Widget _sentLabel() {
    final colors = Catppuccin.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Icon(LucideIcons.check, size: 16, color: colors.subtext0),
          const SizedBox(width: 6),
          Text('Answer sent', style: TextStyle(color: colors.subtext0)),
        ],
      ),
    );
  }

  Future<void> _answer(Future<bool> Function(ZorgSession session) send) async {
    setState(() => _sending = true);
    final sent = await send(ZorgScope.of(context));
    if (!mounted) return;
    setState(() {
      _sending = false;
      _sent = sent;
    });
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.multi,
    required this.selected,
    required this.onTap,
  });

  final QuestionOption option;
  final bool multi;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final description = option.description;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              multi
                  ? (selected ? LucideIcons.squareCheck : LucideIcons.square)
                  : (selected ? LucideIcons.circleDot : LucideIcons.circle),
              size: 20,
              color: selected ? colors.indigo : colors.overlay0,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(option.label),
                  if (description != null && description.isNotEmpty)
                    Text(
                      description,
                      style: TextStyle(fontSize: 12, color: colors.subtext0),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
