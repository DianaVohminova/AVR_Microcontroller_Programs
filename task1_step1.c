/* ***************************************************************************
Name file  : task1_step1.c
Author     : Вохминова Д.О. М3О-122СВ-26
Last edit  : 23.12.2026
About      : Вариант 1 Программа-светофор реализация через UART
*************************************************************************** */
#define F_CPU 8000000UL
#define TIMER0_PRESCALER 1024UL
#define TIMER0_PERIOD_MS 10UL
#define BAUD 9600

// Расчёт констант таймера
#define TIMER0_FREQ_HZ     (1000UL / TIMER0_PERIOD_MS) // Частота прерываний (100 Гц)
#define OCR0_VALUE         (F_CPU / (TIMER0_PRESCALER * TIMER0_FREQ_HZ) - 1)
#define HALF_SECOND_TICKS  (500UL / TIMER0_PERIOD_MS)  // 50 прерываний = 0.5 с
#define DEBOUNCE_TICKS     3                           // 3 прерывания = 30 мс антидребезга

// Маска кнопок PB5 и PB6
#define BTN_MASK           ((1 << PB5) | (1 << PB6))

// Состояния светофора (инверсная логика: 0 — горит, 1 — погашен)
#define ST_RED             0b11111101   // PE1=0 — красный
#define ST_RED_YELLOW      0b11111001   // PE1, PE2=0 — красный + жёлтый
#define ST_GREEN           0b11110111   // PE3=0 — зелёный
#define ST_YELLOW          0b11111011   // PE2=0 — жёлтый
#define ST_ALL_OFF         0b11111111   // Все не горят

#include <avr/io.h>
#include <avr/interrupt.h>
#include <util/delay.h>

// Инициализация UART1
void uart1_init(void)
{
    UCSR1B = 0x00;
    UCSR1C = (1 << UCSZ11) | (1 << UCSZ10);   // 8N1

    unsigned int ubrr = (F_CPU / (16UL * BAUD)) - 1;
    UBRR1H = (unsigned char)(ubrr >> 8);
    UBRR1L = (unsigned char)ubrr;

    UCSR1B = (1 << TXEN1) | (1 << RXEN1);
}

// Передача одного символа через UART
void uart1_transmit(unsigned char data)
{
    while (!(UCSR1A & (1 << UDRE1)));
    UDR1 = data;
}

// Печать строки в UART
void uart1_print(const char *s)
{
    while (*s) uart1_transmit(*s++);
}

// Переменные таймера и опроса кнопок
volatile uint8_t tick_count     = 0;
volatile uint8_t is_half_second = 0;
volatile uint8_t reset_flag     = 0;

void timer0_init(void)
{
    TCCR0 = (1 << WGM01) | (1 << CS02) | (1 << CS01) | (1 << CS00);
    OCR0  = (uint8_t)OCR0_VALUE;
    TIMSK |= (1 << OCIE0);
    TCNT0 = 0;
}

// Прерывание каждые 10 мс
ISR(TIMER0_COMP_vect)
{
    static uint8_t btn_debounce_cnt = 0; // Счётчик стабильного нажатия
    static uint8_t btn_locked       = 0; // Флаг защиты от повторного срабатывания при удержании

    // Проверяем, нажаты ли обе кнопки одновременно (оба бита равны 0)
    if ((PINB & BTN_MASK) == 0) {
        if (!btn_locked) {
            btn_debounce_cnt++;
            if (btn_debounce_cnt >= DEBOUNCE_TICKS) {
                btn_locked     = 1; // Блокируем повторное срабатывание, пока кнопки не отпустят
                reset_flag     = 1; // Поднимаем флаг сброса цикла
                tick_count     = 0; // Обнуляем счётчик полусекунды
                is_half_second = 0;
                return;
            }
        }
    } else {
        // Хотя бы одна кнопка отпущена — сбрасываем счётчик и снимаем блокировку
        btn_debounce_cnt = 0;
        btn_locked       = 0;
    }

    // Отсчёт интервала 0.5 с
    tick_count++;
    if (tick_count >= HALF_SECOND_TICKS) {
        tick_count = 0;
        is_half_second = 1;
    }
}

// Функция ожидания 0.5 с с возможностью досрочного выхода
void wait_half_second(void)
{
    while (!is_half_second && !reset_flag);
    is_half_second = 0;
}

// Функция ожидания интервала из n полусекунд
void wait_n(uint8_t n)
{
    for (uint8_t i = 0; i < n; i++) {
        if (reset_flag) return;
        wait_half_second();
    }
}

int main(void)
{
    // Настройка портов
    DDRE  = 0b00001110;      // PE1–PE3 — выходы на светодиоды
    DDRB  = 0x00;            // PB5, PB6 — входы (кнопки)
    PORTB = BTN_MASK;        // Внутренняя подтяжка к +5В для PB5 и PB6

    uart1_init();
    timer0_init();
    sei();

    _delay_ms(500);
    uart1_print("Traffic light started\r\n");

    while (1) {
        if (reset_flag) {
            reset_flag = 0;
            uart1_print("Cycle reset by buttons!\r\n");
        }

        // 1. Красный — 14 с
        PORTE = ST_RED;
        uart1_print("State: RED (14 s)\r\n");
        wait_n(28);
        if (reset_flag) continue;

        // 2. Красный + жёлтый — 2 с
        PORTE = ST_RED_YELLOW;
        uart1_print("State: RED+YELLOW (2 s)\r\n");
        wait_n(4);
        if (reset_flag) continue;

        // 3. Зелёный — 10 с
        PORTE = ST_GREEN;
        uart1_print("State: GREEN (10 s)\r\n");
        wait_n(20);
        if (reset_flag) continue;

        // 4. Мигающий с частотой 1 Гц зелёный — 4 с
        uart1_print("State: GREEN BLINK (4 s)\r\n");
        for (uint8_t i = 0; i < 4; i++) {
            PORTE = ST_GREEN;
            wait_half_second();
            if (reset_flag) break;

            PORTE = ST_ALL_OFF;
            wait_half_second();
            if (reset_flag) break;
        }
        if (reset_flag) continue;

        // 5. Жёлтый — 2 с
        PORTE = ST_YELLOW;
        uart1_print("State: YELLOW (2 s)\r\n");
        wait_n(4);
        if (reset_flag) continue;
    }
}
