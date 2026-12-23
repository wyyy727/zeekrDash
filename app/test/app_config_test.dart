import 'package:flutter_test/flutter_test.dart';
import 'package:zeekr_core/app_state.dart' show ZeekrConfig;
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/state/client_factory.dart';

void main() {
  group('AppConfig', () {
    test('默认空配置：未配置，列出全部 6 个缺失密钥', () {
      const config = AppConfig();

      expect(config.isConfigured, isFalse);
      expect(config.missingKeys(), kRequiredZeekrKeys);
      expect(config.allowCommands, isFalse);
      expect(config.chargeEstimatePrice, 0);
      expect(config.tspPlatform, '5');
      expect(config.haohanChannelId, '1');
      expect(config.deepseekBaseUrl, 'https://api.deepseek.com');
    });

    test('isConfigured 只看 ACCESS + SECRET（同旧 config.py）', () {
      const config = AppConfig(
        hmacAccessKey: 'dummy-access',
        hmacSecretKey: 'dummy-secret',
      );

      expect(config.isConfigured, isTrue);
      expect(config.missingKeys(), <String>[
        'ZEEKR_PASSWORD_PUBLIC_KEY',
        'ZEEKR_PROD_SECRET',
        'ZEEKR_VIN_KEY',
        'ZEEKR_VIN_IV',
      ]);
    });

    test('缺任一基础密钥即未配置（只有 SECRET 不行）', () {
      const config = AppConfig(hmacSecretKey: 'dummy-secret');

      expect(config.isConfigured, isFalse);
      expect(config.missingKeys(), hasLength(5));
    });

    test('fromEnvironment 读取构建期 dart-define（无 define 时等同默认配置）', () {
      const access = String.fromEnvironment('ZEEKR_HMAC_ACCESS_KEY');
      const secret = String.fromEnvironment('ZEEKR_HMAC_SECRET_KEY');
      const passwordPublicKey = String.fromEnvironment(
        'ZEEKR_PASSWORD_PUBLIC_KEY',
      );
      const prodSecret = String.fromEnvironment('ZEEKR_PROD_SECRET');
      const vinKey = String.fromEnvironment('ZEEKR_VIN_KEY');
      const vinIv = String.fromEnvironment('ZEEKR_VIN_IV');
      const tsp = String.fromEnvironment('ZEEKR_TSP_PLATFORM');
      const allow = String.fromEnvironment(
        'ALLOW_COMMANDS',
        defaultValue: 'false',
      );
      const price = String.fromEnvironment(
        'CHARGE_ESTIMATE_PRICE',
        defaultValue: '0',
      );
      final config = AppConfig.fromEnvironment();

      expect(config.isConfigured, access.isNotEmpty && secret.isNotEmpty);
      expect(config.missingKeys(), <String>[
        if (access.isEmpty) 'ZEEKR_HMAC_ACCESS_KEY',
        if (secret.isEmpty) 'ZEEKR_HMAC_SECRET_KEY',
        if (passwordPublicKey.isEmpty) 'ZEEKR_PASSWORD_PUBLIC_KEY',
        if (prodSecret.isEmpty) 'ZEEKR_PROD_SECRET',
        if (vinKey.isEmpty) 'ZEEKR_VIN_KEY',
        if (vinIv.isEmpty) 'ZEEKR_VIN_IV',
      ]);
      expect(config.tspPlatform, tsp.isEmpty ? '5' : tsp);
      expect(config.allowCommands, parseEnvBool(allow));
      expect(config.chargeEstimatePrice, parseEnvDouble(price));
    });

    test('toZeekrConfig：空 caSecret 回落内置默认（同 Python `or`）', () {
      expect(toZeekrConfig(const AppConfig()).caSecret,
          ZeekrConfig.defaultCaSecret);
      expect(toZeekrConfig(const AppConfig(caSecret: '   ')).caSecret,
          ZeekrConfig.defaultCaSecret);
      expect(toZeekrConfig(const AppConfig(caSecret: '  custom-ca  ')).caSecret,
          'custom-ca');
    });
  });

  group('parseEnvBool（同旧 _env_bool）', () {
    test('空串返回默认值', () {
      expect(parseEnvBool(''), isFalse);
      expect(parseEnvBool('  ', defaultValue: true), isTrue);
    });

    test('1 / true / yes / on 为真（忽略大小写和空白）', () {
      for (final raw in <String>['1', 'true', 'TRUE', 'yes', 'on', ' True ']) {
        expect(parseEnvBool(raw), isTrue, reason: raw);
      }
    });

    test('其他非空值为假', () {
      for (final raw in <String>['0', 'false', 'no', 'off', 'maybe']) {
        expect(parseEnvBool(raw), isFalse, reason: raw);
      }
    });
  });

  group('parseEnvDouble（同旧 _env_float）', () {
    test('解析合法数字', () {
      expect(parseEnvDouble('0.5'), 0.5);
      expect(parseEnvDouble(' 1.25 '), 1.25);
    });

    test('空串或非法值回落到默认值', () {
      expect(parseEnvDouble(''), 0);
      expect(parseEnvDouble('abc'), 0);
      expect(parseEnvDouble('abc', defaultValue: 0.8), 0.8);
    });
  });
}
