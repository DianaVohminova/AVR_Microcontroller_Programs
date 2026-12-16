/* ***************************************************************************
 * Файл       : task2_counter_C.c
 * Автор      : Вохминова Д.О. М3О-122СВ-26
 * Дата       : 04.12.2026
 * Описание   : Вариант 2 Программа-счетчик (реализация на языке C)
 * *************************************************************************** */
#define F_CPU 8000000UL  // Тактовая частота 8 МГц

#include <avr/io.h>
#include <avr/interrupt.h>
#include <stdint.h>

// Константы
#define TIMER0_PRESCALER     1024
#define TIMER0_PERIOD_MS     10
#define DEBOUNCE_TICKS       3    // Антидребезг: 3 тика = 30 мс
#define HOLD_1SEC_TICKS      100  // 1 секунда = 100 тиков по 10 мс
#define MAX_COUNTER          240

// Расчёт начального значения таймера
#define TIMER0_TICKS  ((F_CPU / 1000UL) * TIMER0_PERIOD_MS / TIMER0_PRESCALER)
#define TIMER0_INIT   (256 - TIMER0_TICKS)

// Глобальные переменные
volatile uint8_t Counter = 0;
volatile uint8_t Btn1Ticks = 0;
volatile uint8_t Btn2Ticks = 0;
volatile uint8_t IsIncrement = 0;
volatile uint8_t IsDecrement = 0;
volatile uint8_t IsReset = 0;

// Прототипы функций
void timer0_init(void);
void gpio_init(void);

// Инициализация портов ввода-вывода
void gpio_init(void) {
    // Настройка светодиодов на порту E (PE1-PE3)
    DDRE |= (1 << PE1) | (1 << PE2) | (1 << PE3);
    PORTE = 0xFF; // Все светодиоды выключены (высокий уровень)

    // Настройка кнопок на порту B (PB5, PB6)
    DDRB &= ~((1 << PB5) | (1 << PB6)); // Входы
    PORTB |= (1 << PB5) | (1 << PB6);   // Включаем внутреннюю подтяжку
}

// Инициализация таймера 0
void timer0_init(void) {
    TCCR0 = (1 << CS02) | (1 << CS01) | (1 << CS00); // Предделитель 1024
    TCNT0 = TIMER0_INIT;                             // Начальное значение для 10 мс
    TIMSK |= (1 << TOIE0);                           // Разрешение прерывания по переполнению
}

// Обработчик прерывания таймера 0 (каждые 10 мс)
ISR(TIMER0_OVF_vect) {
    TCNT0 = TIMER0_INIT; // Перезагрузка таймера

    uint8_t buttons = PINB; // Чтение состояния кнопок

    // Проверка одновременного нажатия кнопок (сброс)
    if ((buttons & ((1 << PB5) | (1 << PB6))) == 0) {
        IsReset = 1;
        Btn1Ticks = 0;
        Btn2Ticks = 0;
        return;
    }

    // Обработка кнопки PB5 (инкремент)
    if (!(buttons & (1 << PB5))) { // Кнопка нажата (низкий уровень)
        Btn1Ticks++;
        // Проверка на удержание в течение 1 секунды
        if (Btn1Ticks >= HOLD_1SEC_TICKS) {
            IsIncrement = 1;
            Btn1Ticks = 0;
        }
    } else {
        Btn1Ticks = 0; // Кнопка отпущена
    }

    // Обработка кнопки PB6 (декремент)
    if (!(buttons & (1 << PB6))) { // Кнопка нажата
        Btn2Ticks++;
        if (Btn2Ticks >= HOLD_1SEC_TICKS) {
            IsDecrement = 1;
            Btn2Ticks = 0;
        }
    } else {
        Btn2Ticks = 0; // Кнопка отпущена
    }
}

// Обновление состояния светодиодов
void update_leds(void) {
    uint8_t led_port = 0xFF; // По умолчанию все выключены

    // Зажигаем светодиод, если соответствующий бит счётчика установлен
    if (Counter & 0x01) led_port &= ~(1 << PE1); // Бит 0 -> PE1 (Красный)
    if (Counter & 0x02) led_port &= ~(1 << PE2); // Бит 1 -> PE2 (Жёлтый)
    if (Counter & 0x04) led_port &= ~(1 << PE3); // Бит 2 -> PE3 (Зелёный)

    PORTE = led_port;
}

int main(void) {
    gpio_init();
    timer0_init();

    sei(); // Глобальное разрешение прерываний

    while (1) {
        // Обработка флага сброса (нажаты обе кнопки)
        if (IsReset) {
            Counter = 0;
            IsReset = 0;
            IsIncrement = 0;
            IsDecrement = 0;
            update_leds();
            continue; // Переход к следующей итерации
        }

        // Обработка флага инкремента
        if (IsIncrement) {
            IsIncrement = 0;
            if (Counter < MAX_COUNTER) {
                Counter++;
            }
            update_leds();
        }

        // Обработка флага декремента
        if (IsDecrement) {
            IsDecrement = 0;
            if (Counter > 0) {
                Counter--;
            }
            update_leds();
        }
    }
}