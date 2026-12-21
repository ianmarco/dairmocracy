import 'demo_client.dart';
import 'hub_client.dart';
import 'hub_endpoint.dart';

typedef HubClientFactory = HubClient Function(HubEndpoint endpoint);

/// Cliente real para hubs de verdade; cliente simulado para o hub de demonstração.
HubClient defaultClientFactory(HubEndpoint endpoint) => endpoint.isDemo
    ? DemoHubClient(name: endpoint.name, deviceId: endpoint.id ?? 'demo-1')
    : HttpHubClient(endpoint);
