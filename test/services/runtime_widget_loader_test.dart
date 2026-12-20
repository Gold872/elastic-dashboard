import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:material_ui/material_ui.dart';

import 'package:elastic_dashboard/elastic_sdk.dart';
import 'package:elastic_dashboard/services/nt_connection.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/services/runtime_widget_loader.dart';
import 'package:elastic_dashboard/widgets/draggable_containers/draggable_nt_widget_container.dart';
import 'package:elastic_dashboard/widgets/draggable_containers/models/nt_widget_container_model.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/runtime_declarative_widget.dart';

import '../test_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NTWidgetRegistry.resetExternalRegistrations();
  });

  tearDown(NTWidgetRegistry.resetExternalRegistrations);

  test('RuntimeWidgetSpec parses, round-trips JSON, and validates errors', () {
    expect(
      () => RuntimeWidgetSpec.fromJson({}),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => RuntimeWidgetSpec.fromJson({'name': 'Bad'}),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => RuntimeWidgetSpec.fromJson({
        'name': 'BadNode',
        'layout': {'type': 'unknown_widget'},
      }),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => RuntimePropertySpec.fromJson({'label': 'NoKey', 'type': 'text'}),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => RuntimePropertySpec.fromJson({'key': 'k', 'type': 'text'}),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => RuntimePropertySpec.fromJson({
        'key': 'k',
        'label': 'L',
        'type': 'invalid',
      }),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => RuntimeActionSpec.fromJson({'type': 'explode'}),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => RuntimeWidgetLoader.registerFromJsonString('42'),
      throwsA(isA<FormatException>()),
    );

    final spec = RuntimeWidgetSpec.fromJson({
      'name': 'Pressure Card',
      'aliases': ['Tank Pressure'],
      'data_types': [
        'number',
        'viewable',
        'bool',
        'int',
        'float',
        'double',
        'string',
        'json',
        'raw',
      ],
      'struct_schemas': ['TankState'],
      'min_width': 128,
      'min_height': 128,
      'default_width': 2,
      'default_height': 1,
      'properties': [
        {
          'key': 'accent',
          'label': 'Accent Color',
          'type': 'color',
          'default': '#00FF00',
        },
        {
          'key': 'mode',
          'label': 'Mode',
          'type': 'choice',
          'choices': ['PSI', 'Bar'],
          'default': 'PSI',
        },
        {'key': 'scale', 'label': 'Scale', 'type': 'number', 'default': 1.0},
        {'key': 'title', 'label': 'Header', 'type': 'text', 'default': 'Tank'},
        {'key': 'armed', 'label': 'Armed', 'type': 'bool', 'default': true},
      ],
      'layout': {
        'type': 'box',
        'color': '{{prop.accent}}',
        'border_radius': 10,
        'children': [
          {
            'type': 'text',
            'text': '{{prop.title}}: {{value}} {{prop.mode}}',
            'rules': [
              {'min': 100, 'max': 120, 'color': 'green', 'text': 'READY'},
            ],
          },
          {'type': 'progress', 'min': 0, 'max': 120, 'color': 'blue'},
        ],
      },
    });

    final serialized = spec.toJson();
    expect(serialized['name'], 'Pressure Card');
    expect((serialized['properties'] as List).length, 5);
    expect(spec.matcher.matchesSingleTopic(NT4Type.double()), isTrue);
    expect(
      spec.matcher.matchesSingleTopic(NT4Type.struct('TankState')),
      isTrue,
    );
  });

  testWidgets(
    'Single-topic & multi-topic runtime declarative widgets render, publish, and edit properties',
    (widgetTester) async {
      final prevOnError = FlutterError.onError;
      addTearDown(() => FlutterError.onError = prevOnError);
      FlutterError.onError = ignoreOverflowErrors;
      final preferences = await SharedPreferences.getInstance();
      final NTConnection ntConnection = createMockOnlineNT4(
        virtualTopics: [
          NT4Topic(
            name: '/Shooter/Speed',
            type: NT4Type.double(),
            properties: {},
          ),
          NT4Topic(
            name: '/Intake/state',
            type: NT4Type.string(),
            properties: {},
          ),
          NT4Topic(
            name: '/Intake/RollerEnabled',
            type: NT4Type.boolean(),
            properties: {},
          ),
        ],
      );

      // Register a bundle with 1 single-topic interactive widget and 1 multi-topic widget
      final specs = RuntimeWidgetLoader.registerFromJsonString(
        jsonEncode({
          'widgets': [
            {
              'name': 'Runtime Shooter Card',
              'data_types': ['number'],
              'properties': [
                {
                  'key': 'ok_color',
                  'label': 'OK Color',
                  'type': 'color',
                  'default': 'green',
                },
                {
                  'key': 'unit',
                  'label': 'Unit',
                  'type': 'choice',
                  'choices': ['RPM', 'RPS'],
                  'default': 'RPM',
                },
                {
                  'key': 'target',
                  'label': 'Target',
                  'type': 'number',
                  'default': 3000,
                },
                {
                  'key': 'prefix',
                  'label': 'Prefix',
                  'type': 'text',
                  'default': 'Flywheel',
                },
                {
                  'key': 'enabled_flag',
                  'label': 'Enabled Flag',
                  'type': 'boolean',
                  'default': false,
                },
              ],
              'layout': {
                'type': 'column',
                'children': [
                  {
                    'type': 'box',
                    'color': 'gray',
                    'rules': [
                      {
                        'min': 3000,
                        'color': '{{prop.ok_color}}',
                        'text': 'AT SPEED',
                      },
                    ],
                    'text': '{{prop.prefix}} {{value}} {{prop.unit}}',
                  },
                  {
                    'type': 'progress',
                    'min': 0,
                    'max': 5000,
                    'color': 'orange',
                  },
                  {
                    'type': 'button',
                    'text': 'Preset 3500',
                    'color': 'blue',
                    'action': {'type': 'publish', 'value': 3500.0},
                  },
                ],
              },
            },
            {
              'name': 'Runtime Intake Panel',
              'multi_topic': true,
              'sendable_types': ['RuntimeIntake'],
              'layout': {
                'type': 'row',
                'children': [
                  {
                    'type': 'text',
                    'subtopic': 'state',
                    'text': 'State: {{value}}',
                    'rules': [
                      {'equals': 'HAS_NOTE', 'color': 'yellow'},
                    ],
                  },
                  {'type': 'toggle', 'subtopic': 'RollerEnabled'},
                  {
                    'type': 'button',
                    'text': 'Eject',
                    'action': {
                      'type': 'publish',
                      'subtopic': 'state',
                      'value': 'EJECTING',
                    },
                  },
                ],
              },
            },
          ],
        }),
      );

      expect(specs.length, 2);
      expect(NTWidgetRegistry.isRegistered('Runtime Shooter Card'), isTrue);
      expect(NTWidgetRegistry.isRegistered('RuntimeIntake'), isTrue);

      // Build and mount single-topic runtime widget
      final shooterModel = NTWidgetRegistry.buildNTModelFromType(
        ntConnection,
        preferences,
        null,
        'Runtime Shooter Card',
        '/Shooter/Speed',
        dataType: NT4Type.double(),
      ) as RuntimeSingleTopicWidgetModel;

      final shooterContainer = NTWidgetContainerModel(
        ntConnection: ntConnection,
        preferences: preferences,
        initialPosition: const Rect.fromLTWH(0, 0, 256, 256),
        title: 'Shooter',
        childModel: shooterModel,
        enabled: true,
      );

      final key = GlobalKey();
      await widgetTester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<NTWidgetContainerModel>.value(
              key: key,
              value: shooterContainer,
              child: const DraggableNTWidgetContainer(),
            ),
          ),
        ),
      );
      await widgetTester.pumpAndSettle();

      shooterModel.subscription!.updateValue(1200.0, 10);
      await widgetTester.pumpAndSettle();
      expect(find.text('Flywheel 1200.0 RPM'), findsOneWidget);

      // Tap button to publish 3500.0 -> triggers 'AT SPEED' rule
      await widgetTester.tap(
        find.widgetWithText(ElevatedButton, 'Preset 3500'),
      );
      await widgetTester.pumpAndSettle();
      expect(find.text('AT SPEED'), findsOneWidget);

      // Open Edit Properties and exercise declarative editors
      shooterContainer.showEditProperties(key.currentContext!);
      await widgetTester.pumpAndSettle();

      expect(find.text('OK Color'), findsOneWidget);
      expect(find.text('Unit'), findsOneWidget);
      final prefixInput = find.widgetWithText(DialogTextInput, 'Prefix');
      final targetInput = find.widgetWithText(DialogTextInput, 'Target');
      final flagToggle = find.widgetWithText(
        DialogToggleSwitch,
        'Enabled Flag',
      );
      expect(prefixInput, findsOneWidget);
      expect(targetInput, findsOneWidget);
      expect(flagToggle, findsOneWidget);

      await widgetTester.enterText(prefixInput, 'Main');
      await widgetTester.testTextInput.receiveAction(TextInputAction.done);
      await widgetTester.enterText(targetInput, '4000');
      await widgetTester.testTextInput.receiveAction(TextInputAction.done);
      await widgetTester.ensureVisible(flagToggle);
      await widgetTester.tap(
        find.descendant(
          of: flagToggle,
          matching: find.byType(Switch),
        ),
      );
      await widgetTester.pumpAndSettle();

      expect(shooterModel.propertyValues['prefix'], 'Main');
      expect(shooterModel.propertyValues['target'], 4000.0);
      expect(shooterModel.propertyValues['enabled_flag'], isTrue);

      // Exercise color picker & choice dropdown inside runtime property editors
      final okColorPicker = find.widgetWithText(DialogColorPicker, 'OK Color');
      await widgetTester.ensureVisible(okColorPicker);
      await widgetTester.tap(
        find.descendant(
          of: okColorPicker,
          matching: find.byType(ElevatedButton),
        ),
      );
      await widgetTester.pumpAndSettle();
      await widgetTester.enterText(
        find.widgetWithText(TextField, 'Hex Code'),
        'FF00AA',
      );
      await widgetTester.testTextInput.receiveAction(TextInputAction.done);
      await widgetTester.pump();
      await widgetTester.tap(find.widgetWithText(TextButton, 'Save'));
      await widgetTester.pumpAndSettle();

      await widgetTester.tap(find.text('RPM').last);
      await widgetTester.pumpAndSettle();
      await widgetTester.tap(find.text('RPS').last);
      await widgetTester.pumpAndSettle();
      expect(shooterModel.propertyValues['unit'], 'RPS');

      await widgetTester.tap(find.widgetWithText(TextButton, 'Close'));
      await widgetTester.pumpAndSettle();

      // Round-trip JSON
      final savedShooterJson = shooterContainer.toJson();
      final reloadedShooter = NTWidgetRegistry.buildNTModelFromJson(
        ntConnection,
        preferences,
        'Runtime Shooter Card',
        savedShooterJson['properties'] as Map<String, dynamic>,
      ) as RuntimeSingleTopicWidgetModel;
      expect(reloadedShooter.propertyValues['prefix'], 'Main');

      shooterContainer.softDispose(deleting: true);

      // Mount multi-topic runtime widget and test toggle + subtopic button publish
      final intakeModel = NTWidgetRegistry.buildNTModelFromType(
        ntConnection,
        preferences,
        null,
        'RuntimeIntake',
        '/Intake',
      ) as RuntimeMultiTopicWidgetModel;

      final intakeContainer = NTWidgetContainerModel(
        ntConnection: ntConnection,
        preferences: preferences,
        initialPosition: const Rect.fromLTWH(0, 0, 256, 128),
        title: 'Intake',
        childModel: intakeModel,
        enabled: true,
      );

      await widgetTester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<NTWidgetContainerModel>.value(
              value: intakeContainer,
              child: const DraggableNTWidgetContainer(),
            ),
          ),
        ),
      );
      await widgetTester.pumpAndSettle();

      await widgetTester.tap(find.byType(Switch));
      await widgetTester.pumpAndSettle();
      await widgetTester.tap(find.widgetWithText(ElevatedButton, 'Eject'));
      await widgetTester.pumpAndSettle();
      expect(find.text('State: EJECTING'), findsOneWidget);

      expect(intakeModel.subscriptions.length, 2);
      final savedIntakeJson = intakeContainer.toJson();
      final reloadedIntake = NTWidgetRegistry.buildNTModelFromJson(
        ntConnection,
        preferences,
        'RuntimeIntake',
        savedIntakeJson['properties'] as Map<String, dynamic>,
      ) as RuntimeMultiTopicWidgetModel;
      expect(reloadedIntake.topic, '/Intake');
      reloadedIntake.unSubscribe();

      for (final colorName in [
        'green',
        'red',
        'blue',
        'orange',
        'yellow',
        'white',
        'black',
        'grey',
        'gray',
        '#112233',
        '#80112233',
      ]) {
        expect(parseRuntimeColor(colorName), isNotNull);
      }
      expect(parseRuntimeColor(0xFF112233), isNotNull);
      expect(parseRuntimeColor(null), isNull);
      expect(parseRuntimeColor('not_a_color'), isNull);

      intakeContainer.softDispose(deleting: true);
      intakeContainer.unSubscribe();
    },
  );

  test(
    'RuntimeWidgetLoader loads from local directory and optional WPILib WebServer',
    () async {
      // Non-existent directory returns empty list gracefully
      final missing = await RuntimeWidgetLoader.loadFromDirectoryPath(
        '/nonexistent/elastic/widgets/path',
      );
      expect(missing, isEmpty);

      // Temp directory with 1 valid manifest and 1 malformed file
      final tempDir = await Directory.systemTemp.createTemp('elastic_rt_test_');
      try {
        await File('${tempDir.path}/valid_led.json').writeAsString(
          jsonEncode({
            'name': 'Local DropIn LED',
            'data_types': ['bool'],
            'layout': {'type': 'box', 'color': '#FF3366'},
          }),
        );
        await File('${tempDir.path}/broken.json').writeAsString('{broken');

        final loadedLocal = await RuntimeWidgetLoader.loadFromDirectoryPath(
          tempDir.path,
        );
        expect(loadedLocal.length, 1);
        expect(NTWidgetRegistry.isRegistered('Local DropIn LED'), isTrue);
      } finally {
        await tempDir.delete(recursive: true);
      }

      // Robot WebServer HTTP discovery: disconnected returns empty
      final offlineTelemetry = createMockOfflineNT4();
      final mockClient = MockClient((request) async {
        if (request.url.path == '/widgets/') {
          return Response(
            jsonEncode({
              'files': [
                {'name': 'robot_pid.json'},
                {'name': 'readme.txt'},
                {'name': 'corrupt.json'},
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/widgets/robot_pid.json') {
          return Response(
            jsonEncode([
              {
                'name': 'Robot Served Widget',
                'data_types': ['double'],
                'layout': {'type': 'text', 'text': 'V={{value}}'},
              },
            ]),
            200,
          );
        }
        return Response('{invalid', 200);
      });

      expect(
        await RuntimeWidgetLoader.loadFromRobotWebServer(
          client: mockClient,
          telemetry: offlineTelemetry,
          robotIp: '10.99.99.2',
        ),
        isEmpty,
      );

      final onlineTelemetry = createMockOnlineNT4();
      final loadedRemote = await RuntimeWidgetLoader.loadFromRobotWebServer(
        client: mockClient,
        telemetry: onlineTelemetry,
        robotIp: '10.99.99.2',
      );
      expect(loadedRemote.length, 1);
      expect(NTWidgetRegistry.isRegistered('Robot Served Widget'), isTrue);

      // 404 when robot does not have /widgets/ folder is a silent no-op
      final notFoundClient = MockClient(
        (_) async => Response('Not Found', 404),
      );
      expect(
        await RuntimeWidgetLoader.loadFromRobotWebServer(
          client: notFoundClient,
          telemetry: onlineTelemetry,
          robotIp: '10.99.99.2',
        ),
        isEmpty,
      );
    },
  );
}
