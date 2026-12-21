// Conversões de temperatura e escalas do seletor. Dart puro.
// Mesma regra do hub: °F -> °C arredondado a 1 casa.
import 'models.dart';
import 'stepper_math.dart';

double cToF(double celsius) => celsius * 9 / 5 + 32;

double fToC(double fahrenheit) =>
    (((fahrenheit - 32) * 5 / 9) * 10).roundToDouble() / 10;

/// Escala do seletor − / + da tela de votação: 0 a 50 °C (32 a 122 °F).
///
/// É **mais larga de propósito** que a faixa que o hub aceita (14–30 °C): a pessoa pode
/// escolher um valor absurdo e só depois do "Ok" o hub recusa, com a mensagem bem-humorada.
StepScale stepScaleFor(TempUnit unit) => unit == TempUnit.celsius
    ? const StepScale(min: 0, max: 50, step: 0.5)
    : const StepScale(min: 32, max: 122, step: 1);
