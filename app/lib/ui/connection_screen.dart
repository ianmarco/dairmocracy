import 'package:material_ui/material_ui.dart';

import '../core/hub_endpoint.dart';
import '../core/network_name.dart';
import '../core/strings.dart';
import '../state/connection_controller.dart';
import 'app_footer.dart';
import 'brand_title.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key, required this.controller});

  final ConnectionController controller;

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  final TextEditingController _manual = TextEditingController();

  @override
  void dispose() {
    _manual.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final hubs = controller.hubs;
            final lastHub = controller.lastHub;
            final showLast = lastHub != null && !hubs.any(lastHub.sameDeviceAs);
            // No Android, sem o nome do Wi-Fi: explica a permissão e oferece pedir de novo.
            final showNameHint =
                controller.networkName == null &&
                theme.platform == TargetPlatform.android;

            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 16),
                const BrandTitle(size: 44),
                const SizedBox(height: 8),
                Text(Strings.tagline, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 32),
                Text(Strings.foundHubs, style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (hubs.isEmpty)
                  _SearchStatus(searching: controller.searching)
                else
                  // O Wi-Fi em que o celular está e, dentro dele, o ar-condicionado
                  // escolhido pelo NOME (nunca pelo IP).
                  _HubPicker(controller: controller),
                if (showLast) ...[
                  const SizedBox(height: 16),
                  Text(Strings.lastHub, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.history),
                      title: Text(networkLabel(controller.lastHubNetwork)),
                      subtitle: Text(lastHub.name),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: controller.connecting
                          ? null
                          : () => controller.connect(lastHub),
                    ),
                  ),
                ],
                if (controller.connecting) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  const Text(Strings.connecting),
                ],
                if (showNameHint) ...[
                  const SizedBox(height: 12),
                  Text(
                    Strings.networkNameHint,
                    style: theme.textTheme.bodySmall,
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: const Key('network-name-allow'),
                      onPressed: () => controller.refreshNetworkName(ask: true),
                      child: const Text(Strings.networkNameAllow),
                    ),
                  ),
                ],
                if (controller.discoveryProblem != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    controller.discoveryProblem!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: controller.connecting
                        ? null
                        : controller.startSearch,
                    icon: const Icon(Icons.refresh),
                    label: const Text(Strings.searchAgain),
                  ),
                ),
                const Divider(height: 32),
                // Alternativa quando o hub não é achado sozinho: fica recolhida.
                ExpansionTile(
                  key: const Key('manual-section'),
                  title: Text(
                    Strings.manualTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 12),
                  children: [
                    TextField(
                      key: const Key('manual-address'),
                      controller: _manual,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.go,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: Strings.manualHint,
                      ),
                      onSubmitted: controller.connectManual,
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        key: const Key('manual-connect'),
                        onPressed: controller.connecting
                            ? null
                            : () => controller.connectManual(_manual.text),
                        child: const Text(Strings.connect),
                      ),
                    ),
                  ],
                ),
                if (controller.connectError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    controller.connectError!,
                    key: const Key('connect-error'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: const AppFooter(),
    );
  }
}

class _SearchStatus extends StatelessWidget {
  const _SearchStatus({required this.searching});

  final bool searching;

  @override
  Widget build(BuildContext context) {
    if (!searching) return const Text(Strings.noHubFound);
    return const Row(
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        SizedBox(width: 12),
        Expanded(child: Text(Strings.searchingHubs)),
      ],
    );
  }
}

/// Cartão do grupo "Hubs encontrados": o Wi-Fi atual e, abaixo, o dropdown com os
/// ares-condicionados dessa rede (pelo nome) e o botão Conectar.
class _HubPicker extends StatelessWidget {
  const _HubPicker({required this.controller});

  final ConnectionController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hubs = controller.hubs;
    final selected = controller.selectedHub;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.wifi),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    networkLabel(controller.networkName),
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            KeyedSubtree(
              key: const Key('hub-dropdown'),
              child: DropdownMenu<HubEndpoint>(
                // A chave muda quando a escolha ou a lista muda: assim o campo
                // recomeça já mostrando o aparelho certo.
                key: ValueKey(
                  '${selected?.id ?? selected?.host}:${selected?.port}:${hubs.length}',
                ),
                expandedInsets: EdgeInsets.zero,
                label: const Text(Strings.chooseAc),
                leadingIcon: const Icon(Icons.ac_unit),
                initialSelection: selected,
                requestFocusOnTap: false,
                enabled: !controller.connecting,
                onSelected: (hub) {
                  if (hub != null) controller.selectHub(hub);
                },
                dropdownMenuEntries: [
                  for (final hub in hubs)
                    DropdownMenuEntry<HubEndpoint>(value: hub, label: hub.name),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('connect-selected'),
                onPressed: controller.connecting || selected == null
                    ? null
                    : controller.connectSelected,
                child: const Text(Strings.connect),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
