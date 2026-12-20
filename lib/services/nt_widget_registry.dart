import 'package:dot_cast/dot_cast.dart';
import 'package:elastic_sdk/elastic_sdk.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:material_ui/material_ui.dart';

import 'package:elastic_dashboard/services/log.dart';
import 'package:elastic_dashboard/services/nt4_client.dart';
import 'package:elastic_dashboard/services/nt_connection.dart';
import 'package:elastic_dashboard/services/settings.dart';
import 'package:elastic_dashboard/services/widget_defaults_store.dart';
import 'package:elastic_dashboard/widgets/draggable_containers/draggable_widget_container.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/accelerometer.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/camera_stream.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/command_scheduler.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/command_widget.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/differential_drive.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/driver_station_info.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/dropdown_chooser.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/encoder_widget.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/field_widget.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/gyro.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/motor_controller.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/network_alerts.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/pid_controller.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/power_distribution.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/profiled_pid_controller.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/relay_widget.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/robot_preferences.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/split_button_chooser.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/subsystem_widget.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/swerve_drive_widget.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/three_axis_accelerometer.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/ultrasonic.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/nt_widget.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/runtime_declarative_widget.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/boolean_box.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/graph.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/large_text_display.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/match_time.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/multi_color_view.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/number_bar.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/number_slider.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/radial_gauge.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/single_color_view.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/text_display.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/toggle_button.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/toggle_switch.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/voltage_view.dart';

typedef NTModelJsonProvider<T extends NTWidgetModel> = T Function({
  required Map<String, dynamic> jsonData,
  required NTConnection ntConnection,
  required SharedPreferences preferences,
});

typedef NTModelProvider<T extends NTWidgetModel> = T Function({
  required NTConnection ntConnection,
  required SharedPreferences preferences,
  required String topic,
  NT4Type? dataType,
  double? period,
  NT4StructMeta? ntStructMeta,
});

typedef MultiTopicNTModelProvider<T extends MultiTopicNTWidgetModel> =
    T Function({
      required NTConnection ntConnection,
      required SharedPreferences preferences,
      required String topic,
      double? period,
    });

typedef NTWidgetProvider<T extends NTWidget> = T Function({Key? key});

class _SdkNTWidgetModelAdapter extends NTWidgetModel {
  final ElasticWidgetModel sdkModel;
  final bool isMultiTopic;
  NT4Type? dataType;

  _SdkNTWidgetModelAdapter({
    required this.sdkModel,
    required this.isMultiTopic,
    required super.ntConnection,
    required super.preferences,
    this.dataType,
  }) : super(topic: sdkModel.topic, period: sdkModel.period) {
    if (sdkModel is SingleTopicElasticWidgetModel) {
      dataType ??= (sdkModel as SingleTopicElasticWidgetModel).dataType;
    }
    sdkModel.addListener(notifyListeners);
  }

  @override
  String get type => sdkModel.type;

  @override
  String get topic => sdkModel.topic;

  @override
  set topic(String value) {
    super.topic = value;
    sdkModel.topic = value;
  }

  @override
  double get period => sdkModel.period;

  @override
  set period(double value) {
    super.period = value;
    sdkModel.period = value;
  }

  @override
  void init() => sdkModel.init();

  @override
  void unSubscribe() => sdkModel.unSubscribe();

  @override
  void resetSubscription() => sdkModel.resetSubscription();

  @override
  void softDispose({bool deleting = false}) =>
      sdkModel.softDispose(deleting: deleting);

  @override
  void dispose() {
    sdkModel.removeListener(notifyListeners);
    sdkModel.dispose();
    super.dispose();
  }

  @override
  Map<String, dynamic> toPropertiesJson() => sdkModel.toPropertiesJson();

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    ...sdkModel.toJson(),
    if (!isMultiTopic && dataType != null) 'data_type': dataType!.serialize(),
  };

  @override
  List<String> getAvailableDisplayTypes() {
    if (isMultiTopic) {
      return NTWidgetRegistry.getAvailableDisplayTypesForMultiTopic(type);
    }
    final resolvedType = dataType ?? ntConnection.getTopicFromName(topic)?.type;
    return NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
      dataType: resolvedType,
      currentType: type,
    );
  }

  @override
  List<Widget> getEditProperties(BuildContext context) =>
      sdkModel.buildEditProperties(context);
}

class _SdkNTWidgetAdapter extends NTWidget {
  final ElasticWidgetFactory widgetFactory;

  const _SdkNTWidgetAdapter({super.key, required this.widgetFactory});

  @override
  Widget build(BuildContext context) {
    final model = context.watch<NTWidgetModel>();
    if (model is! _SdkNTWidgetModelAdapter) {
      return const SizedBox.shrink();
    }
    return ElasticModelScope(model: model.sdkModel, child: widgetFactory());
  }
}

class NTWidgetRegistry {
  static final Map<String, NTWidgetProvider> _widgetNameBuildMap = {};

  static final Map<String, NTModelProvider> _modelNameBuildMap = {};

  static final Map<String, NTModelJsonProvider> _modelJsonBuildMap = {};

  static final Map<String, double> _minimumWidthMap = {};
  static final Map<String, double> _minimumHeightMap = {};

  static final Map<String, double> _defaultWidthMap = {};
  static final Map<String, double> _defaultHeightMap = {};

  static final Map<String, String> _aliasToCanonicalMap = {};
  static final Map<String, WidgetMatcher> _singleTopicMatchers = {};
  static final Map<String, WidgetMatcher> _multiTopicMatchers = {};
  static final Set<String> _externalRegistrations = {};

  static const double _normalSize = 128.0;

  NTWidgetRegistry._();

  static bool _initialized = false;
  static void ensureInitialized() {
    if (_initialized) {
      return;
    }

    NT4Type.onParseDebug ??= logger.debug;
    logger.info('Configuring NT Widget Builder');

    // Boolean single-topic widgets (ordered by display priority)
    registerSingleTopic(
      name: BooleanBox.widgetType,
      model: BooleanBoxModel.new,
      widget: BooleanBox.new,
      fromJson: BooleanBoxModel.fromJson,
      matcher: const WidgetMatcher(dataTypes: {NT4DataType.boolean}),
    );

    registerWithoutModel(
      name: ToggleSwitch.widgetType,
      widget: ToggleSwitch.new,
      matcher: const WidgetMatcher(dataTypes: {NT4DataType.boolean}),
    );

    registerWithoutModel(
      name: ToggleButton.widgetType,
      widget: ToggleButton.new,
      minHeight: _normalSize * 0.8,
      matcher: const WidgetMatcher(dataTypes: {NT4DataType.boolean}),
    );

    // Numeric single-topic widgets (ordered by display priority)
    registerSingleTopic(
      name: NumberBar.widgetType,
      model: NumberBarModel.new,
      widget: NumberBar.new,
      fromJson: NumberBarModel.fromJson,
      minHeight: _normalSize,
      matcher: const WidgetMatcher(includeNumbers: true),
    );

    registerSingleTopic(
      name: NumberSlider.widgetType,
      model: NumberSliderModel.new,
      widget: NumberSlider.new,
      fromJson: NumberSliderModel.fromJson,
      minHeight: _normalSize,
      matcher: const WidgetMatcher(includeNumbers: true),
    );

    registerSingleTopic(
      name: VoltageView.widgetType,
      model: VoltageViewModel.new,
      widget: VoltageView.new,
      fromJson: VoltageViewModel.fromJson,
      minHeight: _normalSize,
      matcher: const WidgetMatcher(includeNumbers: true),
    );

    registerSingleTopic(
      name: RadialGaugeWidget.widgetType,
      aliases: {'Simple Dial'},
      model: RadialGaugeModel.new,
      widget: RadialGaugeWidget.new,
      fromJson: RadialGaugeModel.fromJson,
      minWidth: _normalSize * 1.6,
      minHeight: _normalSize * 1.6,
      matcher: const WidgetMatcher(includeNumbers: true),
    );

    registerSingleTopic(
      name: GraphWidget.widgetType,
      model: GraphModel.new,
      widget: GraphWidget.new,
      fromJson: GraphModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 2,
      matcher: const WidgetMatcher(includeNumbers: true),
    );

    registerSingleTopic(
      name: MatchTimeWidget.widgetType,
      model: MatchTimeModel.new,
      widget: MatchTimeWidget.new,
      fromJson: MatchTimeModel.fromJson,
      matcher: const WidgetMatcher(includeNumbers: true),
    );

    // String / String-array color widgets
    registerWithoutModel(
      name: MultiColorView.widgetType,
      widget: MultiColorView.new,
      matcher: const WidgetMatcher(
        dataTypes: {NT4DataType.string},
        isArray: true,
      ),
    );

    registerWithoutModel(
      name: SingleColorView.widgetType,
      widget: SingleColorView.new,
      matcher: const WidgetMatcher(
        dataTypes: {NT4DataType.string},
        isArray: false,
      ),
    );

    // Generic viewable single-topic widgets
    registerSingleTopic(
      name: TextDisplay.widgetType,
      aliases: {'Text View'},
      model: TextDisplayModel.new,
      widget: TextDisplay.new,
      fromJson: TextDisplayModel.fromJson,
      matcher: const WidgetMatcher(includeViewable: true),
    );

    registerWithoutModel(
      name: LargeTextDisplay.widgetType,
      widget: LargeTextDisplay.new,
      minHeight: _normalSize * 0.8,
      matcher: const WidgetMatcher(includeViewable: true),
    );

    // Multi-topic widgets
    registerMultiTopic(
      name: AccelerometerWidget.widgetType,
      model: AccelerometerModel.new,
      widget: AccelerometerWidget.new,
      fromJson: AccelerometerModel.fromJson,
    );

    registerMultiTopic(
      name: CameraStreamWidget.widgetType,
      model: CameraStreamModel.new,
      widget: CameraStreamWidget.new,
      fromJson: CameraStreamModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 2,
      defaultWidth: 2,
      defaultHeight: 2,
    );

    registerMultiTopic(
      name: CommandSchedulerWidget.widgetType,
      model: CommandSchedulerModel.new,
      widget: CommandSchedulerWidget.new,
      fromJson: CommandSchedulerModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 2,
      defaultWidth: 2,
      defaultHeight: 3,
    );

    registerMultiTopic(
      name: CommandWidget.widgetType,
      model: CommandModel.new,
      widget: CommandWidget.new,
      fromJson: CommandModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 0.90,
      defaultWidth: 2,
    );

    registerMultiTopic(
      name: DifferentialDrive.widgetType,
      aliases: {'Differential Drivebase'},
      model: DifferentialDriveModel.new,
      widget: DifferentialDrive.new,
      fromJson: DifferentialDriveModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 2,
      defaultWidth: 3,
      defaultHeight: 2,
    );

    registerMultiTopic(
      name: DriverStationInfo.widgetType,
      aliases: {'DriverStation', 'FMSInfo'},
      model: DriverStationInfoModel.new,
      widget: DriverStationInfo.new,
      fromJson: DriverStationInfoModel.fromJson,
      minWidth: _normalSize * 3,
      minHeight: _normalSize,
      defaultWidth: 3,
    );

    registerMultiTopic(
      name: DropdownChooser.widgetType,
      aliases: {'Selectable', 'ComboBox Chooser', 'String Chooser'},
      model: DropdownChooserModel.new,
      widget: DropdownChooser.new,
      fromJson: DropdownChooserModel.fromJson,
      minHeight: _normalSize * 0.85,
      matcher: const WidgetMatcher(displayGroup: 'String Chooser'),
    );

    registerMultiTopic(
      name: EncoderWidget.widgetType,
      aliases: {'Quadrature Encoder'},
      model: EncoderModel.new,
      widget: EncoderWidget.new,
      fromJson: EncoderModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 0.86,
      defaultWidth: 2,
    );

    registerMultiTopic(
      name: FieldWidget.widgetType,
      aliases: {'Field2d'},
      model: FieldWidgetModel.new,
      widget: FieldWidget.new,
      fromJson: FieldWidgetModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 2,
      defaultWidth: 2,
      defaultHeight: 2,
    );

    registerMultiTopic(
      name: Gyro.widgetType,
      model: GyroModel.new,
      widget: Gyro.new,
      fromJson: GyroModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 2,
      defaultWidth: 2,
      defaultHeight: 2,
    );

    registerMultiTopic(
      name: MotorController.widgetType,
      aliases: {'Nidec Brushless'},
      model: MotorControllerModel.new,
      widget: MotorController.new,
      fromJson: MotorControllerModel.fromJson,
      minHeight: _normalSize * 0.92,
    );

    registerMultiTopic(
      name: NetworkAlerts.widgetType,
      model: NetworkAlertsModel.new,
      widget: NetworkAlerts.new,
      fromJson: NetworkAlertsModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 2,
      defaultWidth: 2,
      defaultHeight: 3,
    );

    registerMultiTopic(
      name: PIDControllerWidget.widgetType,
      aliases: {'PID Controller'},
      model: PIDControllerModel.new,
      widget: PIDControllerWidget.new,
      fromJson: PIDControllerModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 3,
      defaultWidth: 2,
      defaultHeight: 3,
    );

    registerMultiTopic(
      name: PowerDistribution.widgetType,
      aliases: {'PDP'},
      model: PowerDistributionModel.new,
      widget: PowerDistribution.new,
      fromJson: PowerDistributionModel.fromJson,
      minWidth: _normalSize * 3,
      minHeight: _normalSize * 3,
      defaultWidth: 3,
      defaultHeight: 4,
    );

    registerMultiTopic(
      name: ProfiledPIDControllerWidget.widgetType,
      model: ProfiledPIDControllerModel.new,
      widget: ProfiledPIDControllerWidget.new,
      fromJson: ProfiledPIDControllerModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 3,
      defaultWidth: 2,
      defaultHeight: 3,
    );

    registerMultiTopic(
      name: RelayWidget.widgetType,
      model: RelayModel.new,
      widget: RelayWidget.new,
      fromJson: RelayModel.fromJson,
      minHeight: _normalSize * 2,
      defaultHeight: 2,
    );

    registerMultiTopic(
      name: RobotPreferences.widgetType,
      model: RobotPreferencesModel.new,
      widget: RobotPreferences.new,
      fromJson: RobotPreferencesModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 2,
      defaultWidth: 2,
      defaultHeight: 3,
    );

    registerMultiTopic(
      name: SplitButtonChooser.widgetType,
      model: SplitButtonChooserModel.new,
      widget: SplitButtonChooser.new,
      fromJson: SplitButtonChooserModel.fromJson,
      matcher: const WidgetMatcher(displayGroup: 'String Chooser'),
    );

    registerMultiTopic(
      name: SubsystemWidget.widgetType,
      model: SubsystemModel.new,
      widget: SubsystemWidget.new,
      fromJson: SubsystemModel.fromJson,
      minWidth: _normalSize * 2,
      defaultWidth: 2,
    );

    registerMultiTopic(
      name: SwerveDriveWidget.widgetType,
      aliases: {'YAGSL Swerve Drive'},
      model: SwerveDriveWidgetModel.new,
      widget: SwerveDriveWidget.new,
      fromJson: SwerveDriveWidgetModel.fromJson,
      minWidth: _normalSize * 2,
      minHeight: _normalSize * 2,
      defaultWidth: 2,
      defaultHeight: 2,
    );

    registerMultiTopic(
      name: ThreeAxisAccelerometer.widgetType,
      aliases: {'3AxisAccelerometer'},
      model: ThreeAxisAccelerometerModel.new,
      widget: ThreeAxisAccelerometer.new,
      fromJson: ThreeAxisAccelerometerModel.fromJson,
    );

    registerMultiTopic(
      name: Ultrasonic.widgetType,
      model: UltrasonicModel.new,
      widget: Ultrasonic.new,
      fromJson: UltrasonicModel.fromJson,
      minWidth: _normalSize * 2,
      defaultWidth: 2,
    );

    _initialized = true;
  }

  static String canonicalName(String typeOrAlias) {
    ensureInitialized();
    return _aliasToCanonicalMap[typeOrAlias] ?? typeOrAlias;
  }

  static List<String> getAvailableDisplayTypesForSingleTopic({
    required NT4Type? dataType,
    required String currentType,
  }) {
    ensureInitialized();

    if (dataType == null) {
      return [currentType];
    }

    final specificTypes = <String>[];
    final fallbackTypes = <String>[];

    for (final entry in _singleTopicMatchers.entries) {
      if (!entry.value.matchesSingleTopic(dataType)) {
        continue;
      }
      if (entry.value.isGenericViewableFallback) {
        fallbackTypes.add(entry.key);
      } else {
        specificTypes.add(entry.key);
      }
    }

    return <String>{
      ...specificTypes,
      ...fallbackTypes,
      currentType,
    }.toList();
  }

  static List<String> getAvailableDisplayTypesForMultiTopic(
    String currentType,
  ) {
    ensureInitialized();

    final canonical = canonicalName(currentType);
    final group = _multiTopicMatchers[canonical]?.displayGroup;
    if (group == null) {
      return [currentType];
    }

    final matches = <String>[
      for (final entry in _multiTopicMatchers.entries)
        if (entry.value.displayGroup == group) entry.key,
    ];
    if (!matches.contains(canonical) && !matches.contains(currentType)) {
      matches.add(currentType);
    }
    return matches;
  }

  static String? matchUntypedTableWidgetType(
    bool Function(String rowName) hasRow,
  ) {
    ensureInitialized();

    for (final entry in _multiTopicMatchers.entries) {
      if (entry.value.matchesUntypedTable(hasRow)) {
        return entry.key;
      }
    }
    return null;
  }

  static String? matchPrimarySingleTopicWidgetType(NT4Type dataType) {
    ensureInitialized();

    for (final entry in _singleTopicMatchers.entries) {
      if (!entry.value.isGenericViewableFallback &&
          entry.value.matchesSingleTopic(dataType)) {
        return entry.key;
      }
    }
    return null;
  }

  static NTWidget? buildNTWidgetFromModel(NTWidgetModel model, {Key? key}) {
    ensureInitialized();

    if (_widgetNameBuildMap.containsKey(model.type)) {
      return _widgetNameBuildMap[model.type]!(key: key);
    }
    return null;
  }

  static NTWidgetModel buildNTModelFromType(
    NTConnection ntConnection,
    SharedPreferences preferences,
    NT4StructMeta? ntStructMeta,
    String type,
    String topic, {
    NT4Type? dataType,
    double? period,
    bool ignoreSavedDefaults = false,
  }) {
    ensureInitialized();

    final canonical = canonicalName(type);
    final savedDefaults = ignoreSavedDefaults
        ? null
        : WidgetDefaultsStore.getDefaults(preferences, canonical);

    if (savedDefaults != null && _modelJsonBuildMap.containsKey(type)) {
      final mergedJson = <String, dynamic>{
        ...savedDefaults,
        'topic': topic,
        'data_type': ?dataType?.serialize(),
        'struct_meta': ?ntStructMeta?.toJson(),
        'period': ?period,
      };
      return _modelJsonBuildMap[type]!(
        ntConnection: ntConnection,
        preferences: preferences,
        jsonData: mergedJson,
      );
    }

    period ??=
        preferences.getDouble(PrefKeys.defaultPeriod) ?? Defaults.defaultPeriod;

    if (_modelNameBuildMap.containsKey(type)) {
      return _modelNameBuildMap[type]!(
        ntConnection: ntConnection,
        preferences: preferences,
        topic: topic,
        ntStructMeta: ntStructMeta,
        dataType: dataType,
        period: period,
      );
    }

    return SingleTopicNTWidgetModel.createDefault(
      ntConnection: ntConnection,
      preferences: preferences,
      type: type,
      topic: topic,
      ntStructMeta: ntStructMeta,
      dataType: dataType,
      period: period,
    );
  }

  static NTWidgetModel buildNTModelFromJson(
    NTConnection ntConnection,
    SharedPreferences preferences,
    String type,
    Map<String, dynamic> jsonData, {
    Function(String message)? onWidgetTypeNotFound,
  }) {
    ensureInitialized();

    if (_modelJsonBuildMap.containsKey(type)) {
      return _modelJsonBuildMap[type]!(
        ntConnection: ntConnection,
        preferences: preferences,
        jsonData: jsonData,
      );
    }

    onWidgetTypeNotFound?.call(
      'Unknown widget type: \'$type\', defaulting to Empty Model.',
    );
    return SingleTopicNTWidgetModel.createDefault(
      ntConnection: ntConnection,
      preferences: preferences,
      type: type,
      topic: tryCast(jsonData['topic']) ?? '',
      dataType: NT4Type.parseNullable(tryCast(jsonData['data_type'])),
      period: tryCast(jsonData['period']),
    );
  }

  static double getMinimumWidth(NTWidgetModel widget) {
    ensureInitialized();

    if (_minimumWidthMap.containsKey(widget.type)) {
      return _minimumWidthMap[widget.type]!;
    } else {
      return (widget.preferences.getInt(PrefKeys.gridSize) ?? Defaults.gridSize)
          .toDouble();
    }
  }

  static double getMinimumHeight(NTWidgetModel widget) {
    ensureInitialized();

    if (_minimumHeightMap.containsKey(widget.type)) {
      return _minimumHeightMap[widget.type]!;
    } else {
      return (widget.preferences.getInt(PrefKeys.gridSize) ?? Defaults.gridSize)
          .toDouble();
    }
  }

  static double getDefaultWidth(NTWidgetModel widget) {
    ensureInitialized();

    double snappedNormal = DraggableWidgetContainer.snapToGrid(
      _normalSize,
      widget.preferences.getInt(PrefKeys.gridSize),
    );

    if (snappedNormal < _normalSize) {
      snappedNormal +=
          widget.preferences.getInt(PrefKeys.gridSize) ?? Defaults.gridSize;
    }

    if (_defaultWidthMap.containsKey(widget.type)) {
      return snappedNormal * _defaultWidthMap[widget.type]!;
    }
    return snappedNormal;
  }

  static double getDefaultHeight(NTWidgetModel widget) {
    ensureInitialized();

    double snappedNormal = DraggableWidgetContainer.snapToGrid(
      _normalSize,
      widget.preferences.getInt(PrefKeys.gridSize),
    );

    if (snappedNormal < _normalSize) {
      snappedNormal +=
          widget.preferences.getInt(PrefKeys.gridSize) ?? Defaults.gridSize;
    }

    if (_defaultHeightMap.containsKey(widget.type)) {
      return snappedNormal * _defaultHeightMap[widget.type]!;
    }
    return snappedNormal;
  }

  static double getNormalSize([int? gridSize]) =>
      DraggableWidgetContainer.snapToGrid(_normalSize, gridSize);

  static bool isRegistered(String name) {
    ensureInitialized();

    return (_modelNameBuildMap.containsKey(name) &&
            _modelJsonBuildMap.containsKey(name)) ||
        _widgetNameBuildMap.containsKey(name);
  }

  static WidgetConfigContext _buildConfigContext(
    SharedPreferences preferences,
  ) => WidgetConfigContext(
    defaultPeriod:
        preferences.getDouble(PrefKeys.defaultPeriod) ?? Defaults.defaultPeriod,
    defaultGraphPeriod:
        preferences.getDouble(PrefKeys.defaultGraphPeriod) ??
        Defaults.defaultGraphPeriod,
    gridSize: preferences.getInt(PrefKeys.gridSize) ?? Defaults.gridSize,
    cornerRadius:
        preferences.getDouble(PrefKeys.cornerRadius) ?? Defaults.cornerRadius,
  );

  /// Registers a compile-time `ElasticPlugin` and all of its widget entries.
  static void registerPlugin(ElasticPlugin plugin) {
    ensureInitialized();
    for (final registration in plugin.widgets) {
      registerSdkWidget(registration);
    }
    plugin.onRegister();
  }

  /// Registers an `ElasticWidgetRegistration` from `package:elastic_sdk`.
  static void
  registerSdkWidget<M extends ElasticWidgetModel, W extends ElasticWidget>(
    ElasticWidgetRegistration<M, W> registration,
  ) {
    ensureInitialized();
    final allNames = {
      registration.name,
      ...registration.aliases,
      ...registration.matcher.sendableTypes,
    };
    for (final alias in allNames) {
      _aliasToCanonicalMap[alias] = registration.name;
      _externalRegistrations.add(alias);
    }
    if (registration.isMultiTopic) {
      _multiTopicMatchers[registration.name] = registration.matcher;
    } else {
      _singleTopicMatchers[registration.name] = registration.matcher;
    }

    registerWithAlias(
      names: allNames,
      model:
          ({
            required NTConnection ntConnection,
            required SharedPreferences preferences,
            required String topic,
            NT4Type? dataType,
            double? period,
            NT4StructMeta? ntStructMeta,
          }) => _SdkNTWidgetModelAdapter(
            sdkModel: registration.createModel(
              telemetry: ntConnection,
              config: _buildConfigContext(preferences),
              topic: topic,
              dataType: dataType,
              period: period,
            ),
            isMultiTopic: registration.isMultiTopic,
            ntConnection: ntConnection,
            preferences: preferences,
            dataType: dataType,
          ),
      widget: ({Key? key}) => _SdkNTWidgetAdapter(
        key: key,
        widgetFactory: registration.buildWidget,
      ),
      fromJson:
          ({
            required Map<String, dynamic> jsonData,
            required NTConnection ntConnection,
            required SharedPreferences preferences,
          }) => _SdkNTWidgetModelAdapter(
            sdkModel: registration.fromJson(
              telemetry: ntConnection,
              config: _buildConfigContext(preferences),
              jsonData: jsonData,
            ),
            isMultiTopic: registration.isMultiTopic,
            ntConnection: ntConnection,
            preferences: preferences,
            dataType: NT4Type.parseNullable(tryCast(jsonData['data_type'])),
          ),
      minWidth: registration.minWidth,
      minHeight: registration.minHeight,
      defaultWidth: registration.defaultWidth,
      defaultHeight: registration.defaultHeight,
    );
  }

  /// Registers an AOT-safe declarative `RuntimeWidgetSpec` loaded from JSON.
  static void registerRuntimeSpec(RuntimeWidgetSpec spec) {
    ensureInitialized();
    final allNames = {
      spec.name,
      ...spec.aliases,
      ...spec.matcher.sendableTypes,
    };
    for (final alias in allNames) {
      _aliasToCanonicalMap[alias] = spec.name;
      _externalRegistrations.add(alias);
    }

    if (spec.isMultiTopic) {
      _multiTopicMatchers[spec.name] = spec.matcher;
      registerMultiTopic(
        name: spec.name,
        aliases: {...spec.aliases, ...spec.matcher.sendableTypes},
        model:
            ({
              required NTConnection ntConnection,
              required SharedPreferences preferences,
              required String topic,
              double? period,
            }) => RuntimeMultiTopicWidgetModel(
              spec: spec,
              ntConnection: ntConnection,
              preferences: preferences,
              topic: topic,
              period: period,
            ),
        widget: RuntimeDeclarativeWidget.new,
        fromJson:
            ({
              required Map<String, dynamic> jsonData,
              required NTConnection ntConnection,
              required SharedPreferences preferences,
            }) => RuntimeMultiTopicWidgetModel.fromJson(
              spec: spec,
              ntConnection: ntConnection,
              preferences: preferences,
              jsonData: jsonData,
            ),
        minWidth: spec.minWidth,
        minHeight: spec.minHeight,
        defaultWidth: spec.defaultWidth,
        defaultHeight: spec.defaultHeight,
        matcher: spec.matcher,
      );
    } else {
      _singleTopicMatchers[spec.name] = spec.matcher;
      registerSingleTopic(
        name: spec.name,
        aliases: spec.aliases,
        model:
            ({
              required NTConnection ntConnection,
              required SharedPreferences preferences,
              required String topic,
              NT4Type? dataType,
              double? period,
              NT4StructMeta? ntStructMeta,
            }) => RuntimeSingleTopicWidgetModel(
              spec: spec,
              ntConnection: ntConnection,
              preferences: preferences,
              topic: topic,
              dataType: dataType,
              period: period,
              ntStructMeta: ntStructMeta,
            ),
        widget: RuntimeDeclarativeWidget.new,
        fromJson:
            ({
              required Map<String, dynamic> jsonData,
              required NTConnection ntConnection,
              required SharedPreferences preferences,
            }) => RuntimeSingleTopicWidgetModel.fromJson(
              spec: spec,
              ntConnection: ntConnection,
              preferences: preferences,
              jsonData: jsonData,
            ),
        minWidth: spec.minWidth,
        minHeight: spec.minHeight,
        defaultWidth: spec.defaultWidth,
        defaultHeight: spec.defaultHeight,
        matcher: spec.matcher,
      );
    }
  }

  static void unregister(String name) {
    final canonical = _aliasToCanonicalMap[name] ?? name;
    final relatedAliases = _aliasToCanonicalMap.entries
        .where((e) => e.value == canonical)
        .map((e) => e.key)
        .toList();
    for (final key in {canonical, ...relatedAliases}) {
      _modelNameBuildMap.remove(key);
      _modelJsonBuildMap.remove(key);
      _widgetNameBuildMap.remove(key);
      _minimumWidthMap.remove(key);
      _minimumHeightMap.remove(key);
      _defaultWidthMap.remove(key);
      _defaultHeightMap.remove(key);
      _aliasToCanonicalMap.remove(key);
      _externalRegistrations.remove(key);
    }
    _singleTopicMatchers.remove(canonical);
    _multiTopicMatchers.remove(canonical);
  }

  @visibleForTesting
  static void resetExternalRegistrations() {
    for (final name in _externalRegistrations.toList()) {
      unregister(name);
    }
  }

  static void registerSingleTopic<
    ModelType extends SingleTopicNTWidgetModel,
    WidgetType extends NTWidget
  >({
    required String name,
    Set<String>? aliases,
    required NTModelProvider<ModelType> model,
    required NTWidgetProvider<WidgetType> widget,
    required NTModelJsonProvider<ModelType> fromJson,
    double? minWidth,
    double? minHeight,
    double? defaultWidth,
    double? defaultHeight,
    WidgetMatcher? matcher,
  }) {
    final allNames = {name, ...?aliases};
    for (final alias in allNames) {
      _aliasToCanonicalMap[alias] = name;
    }
    if (matcher != null) {
      _singleTopicMatchers[name] = matcher;
    }
    registerWithAlias(
      names: allNames,
      model: model,
      widget: widget,
      fromJson: fromJson,
      minWidth: minWidth,
      minHeight: minHeight,
      defaultWidth: defaultWidth,
      defaultHeight: defaultHeight,
    );
  }

  static void registerMultiTopic<
    ModelType extends MultiTopicNTWidgetModel,
    WidgetType extends NTWidget
  >({
    required String name,
    Set<String>? aliases,
    required MultiTopicNTModelProvider<ModelType> model,
    required NTWidgetProvider<WidgetType> widget,
    required NTModelJsonProvider<ModelType> fromJson,
    double? minWidth,
    double? minHeight,
    double? defaultWidth,
    double? defaultHeight,
    WidgetMatcher? matcher,
  }) {
    final allNames = {name, ...?aliases};
    for (final alias in allNames) {
      _aliasToCanonicalMap[alias] = name;
    }
    if (matcher != null) {
      _multiTopicMatchers[name] = matcher;
    }
    registerWithAlias(
      names: allNames,
      model:
          ({
            required NTConnection ntConnection,
            required SharedPreferences preferences,
            required String topic,
            double? period,
            NT4Type? dataType,
            NT4StructMeta? ntStructMeta,
          }) => model(
            ntConnection: ntConnection,
            preferences: preferences,
            topic: topic,
            period: period,
          ),
      widget: widget,
      fromJson: fromJson,
      minWidth: minWidth,
      minHeight: minHeight,
      defaultWidth: defaultWidth,
      defaultHeight: defaultHeight,
    );
  }

  static void registerWithoutModel<WidgetType extends NTWidget>({
    required String name,
    Set<String>? aliases,
    required NTWidgetProvider<WidgetType> widget,
    double? minWidth,
    double? minHeight,
    double? defaultWidth,
    double? defaultHeight,
    WidgetMatcher? matcher,
  }) {
    final allNames = {name, ...?aliases};
    for (final alias in allNames) {
      _aliasToCanonicalMap[alias] = name;
    }
    if (matcher != null) {
      _singleTopicMatchers[name] = matcher;
    }
    registerWithAlias(
      names: allNames,
      model:
          ({
            required NTConnection ntConnection,
            required SharedPreferences preferences,
            required String topic,
            double? period,
            NT4Type? dataType,
            NT4StructMeta? ntStructMeta,
          }) => SingleTopicNTWidgetModel.createDefault(
            ntConnection: ntConnection,
            preferences: preferences,
            topic: topic,
            period: period,
            type: name,
            dataType: dataType,
            ntStructMeta: ntStructMeta,
          ),
      widget: widget,
      fromJson:
          ({required jsonData, required ntConnection, required preferences}) =>
              SingleTopicNTWidgetModel.createDefaultFromJson(
                ntConnection: ntConnection,
                preferences: preferences,
                jsonData: jsonData,
                type: name,
              ),
      minWidth: minWidth,
      minHeight: minHeight,
      defaultWidth: defaultWidth,
      defaultHeight: defaultHeight,
    );
  }

  static void
  register<ModelType extends NTWidgetModel, WidgetType extends NTWidget>({
    required String name,
    required NTModelProvider<ModelType> model,
    required NTWidgetProvider<WidgetType> widget,
    required NTModelJsonProvider<ModelType> fromJson,
    required double? minWidth,
    required double? minHeight,
    required double? defaultWidth,
    required double? defaultHeight,
  }) {
    _modelNameBuildMap.addAll({name: model});
    _modelJsonBuildMap.addAll({name: fromJson});
    _widgetNameBuildMap.addAll({name: widget});

    if (minWidth != null) {
      _minimumWidthMap.addAll({name: minWidth});
    }
    if (minHeight != null) {
      _minimumHeightMap.addAll({name: minHeight});
    }
    if (defaultWidth != null) {
      _defaultWidthMap.addAll({name: defaultWidth});
    }
    if (defaultHeight != null) {
      _defaultHeightMap.addAll({name: defaultHeight});
    }
  }

  static void registerWithAlias<
    ModelType extends NTWidgetModel,
    WidgetType extends NTWidget
  >({
    required Set<String> names,
    required NTModelProvider<ModelType> model,
    required NTWidgetProvider<WidgetType> widget,
    required NTModelJsonProvider<ModelType> fromJson,
    required double? minWidth,
    required double? minHeight,
    required double? defaultWidth,
    required double? defaultHeight,
  }) {
    for (String name in names) {
      register(
        name: name,
        model: model,
        widget: widget,
        fromJson: fromJson,
        minHeight: minHeight,
        minWidth: minWidth,
        defaultHeight: defaultHeight,
        defaultWidth: defaultWidth,
      );
    }
  }
}
