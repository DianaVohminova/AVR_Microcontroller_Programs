/* ***************************************************************************
Name file  : task1_step2.c
Author     : Вохминова Д.О. М3О-122СВ-26
Last edit  : 23.12.2026
About      : Вариант 1 Светофор с отладкой и настройкой длительности через UART
*************************************************************************** */
#define F_CPU 8000000UL

#include <avr/io.h>
#include <avr/interrupt.h>
#include <util/delay.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>

#define TIMER0_PRESCALER 1024UL
#define TIMER0_PERIOD_MS 10UL
#define BAUD 9600

// Расчёт констант таймера
#define TIMER0_FREQ_HZ     (1000UL / TIMER0_PERIOD_MS) // 100 Гц (период 10 мс)
#define OCR0_VALUE         (F_CPU / (TIMER0_PRESCALER * TIMER0_FREQ_HZ) - 1)
#define HALF_SECOND_TICKS  (500UL / TIMER0_PERIOD_MS)  // 50 тиков = 0.5 с
#define DEBOUNCE_TICKS     3                           // 30 мс антидребезг кнопок

// Маска кнопок PB5 и PB6
#define BTN_MASK           ((1 << PB5) | (1 << PB6))

// Состояния светофора (инверсная логика: 0 — горит, 1 — погашен)
#define ST_RED             0b11111101   // PE1=0 — красный
#define ST_RED_YELLOW      0b11111001   // PE1, PE2=0 — красный + жёлтый
#define ST_GREEN           0b11110111   // PE3=0 — зелёный
#define ST_YELLOW          0b11111011   // PE2=0 — жёлтый
#define ST_ALL_OFF         0b11111111   // Все погашены

// Буфер приёма команд по UART
#define RX_BUF_SIZE        24

// Исходные длительности фаз светофора по умолчанию
#define DEFAULT_RED          14
#define DEFAULT_RED_YELLOW   2
#define DEFAULT_GREEN        10
#define DEFAULT_GREEN_BLINK  4
#define DEFAULT_YELLOW       2

// Текущие длительности фаз в секундах
uint8_t dur_red         = DEFAULT_RED;
uint8_t dur_red_yellow  = DEFAULT_RED_YELLOW;
uint8_t dur_green       = DEFAULT_GREEN;
uint8_t dur_green_blink = DEFAULT_GREEN_BLINK;
uint8_t dur_yellow      = DEFAULT_YELLOW;

// Переменные таймера и кнопок
volatile uint8_t tick_count     = 0;
volatile uint8_t is_half_second = 0;
volatile uint8_t reset_flag     = 0;

// Переменные приёма UART
volatile char    rx_buf[RX_BUF_SIZE];
volatile uint8_t rx_idx       = 0;
volatile uint8_t cmd_received = 0;

// Инициализация UART1 (с прерыванием по приёму)
void uart1_init(void)
{
    UCSR1B = 0x00;
    UCSR1C = (1 << UCSZ11) | (1 << UCSZ10); // 8N1

    unsigned int ubrr = (F_CPU / (16UL * BAUD)) - 1;
    UBRR1H = (unsigned char)(ubrr >> 8);
    UBRR1L = (unsigned char)ubrr;

    // Включаем передатчик, приёмник и прерывание по завершении приёма (RXCIE1)
    UCSR1B = (1 << TXEN1) | (1 << RXEN1) | (1 << RXCIE1);
}

void uart1_transmit(unsigned char data)
{
    while (!(UCSR1A & (1 << UDRE1)));
    UDR1 = data;
}

void uart1_print(const char *s)
{
    while (*s) uart1_transmit(*s++);
}

// Сброс длительностей к исходным значениям
void reset_default_durations(void)
{
    dur_red         = DEFAULT_RED;
    dur_red_yellow  = DEFAULT_RED_YELLOW;
    dur_green       = DEFAULT_GREEN;
    dur_green_blink = DEFAULT_GREEN_BLINK;
    dur_yellow      = DEFAULT_YELLOW;
}

// Печать статуса фазы с актуальной длительностью
void print_state(const char *name, uint8_t seconds)
{
    char msg[48];
    snprintf(msg, sizeof(msg), "State: %s (%u s)\r\n", name, seconds);
    uart1_print(msg);
}

// Вывод текущих настроек длительности
void print_settings(void)
{
    char msg[96];
    snprintf(msg, sizeof(msg),
             "Current durations -> R=%u s, RY=%u s, G=%u s, GB=%u s, Y=%u s\r\n",
             dur_red, dur_red_yellow, dur_green, dur_green_blink, dur_yellow);
    uart1_print(msg);
}

// Разбор и применение команды, полученной от CuteCom
void process_uart_command(void)
{
    if (!cmd_received) return;

    char local_cmd[RX_BUF_SIZE];
    cli(); // Кратковременно запрещаем прерывания при копировании буфера
    strcpy(local_cmd, (const char *)rx_buf);
    cmd_received = 0;
    sei();

    // Игнорируем пустые строки
    if (local_cmd[0] == '\0') return;

    // Разбор команды info
    if (strcmp(local_cmd, "INFO") == 0 || strcmp(local_cmd, "info") == 0) {
        print_settings();
        return;
    }

    // Разбор команды reset
    if (strcmp(local_cmd, "RESET") == 0 || strcmp(local_cmd, "reset") == 0) {
        reset_default_durations();
        uart1_print("OK (Defaults restored): ");
        print_settings();
        return;
    }

    // Ищем знак '=' в команде (формат: КОД=ЗНАЧЕНИЕ)
    char *eq = strchr(local_cmd, '=');
    if (eq == NULL) {
        uart1_print("ERR: Unknown command. Use R=10, RY=2, G=8, GB=4, Y=2 or INFO\r\n");
        return;
    }

    *eq = '\0';               // Разделяем строку на имя параметра и число
    const char *key = local_cmd;
    int val = atoi(eq + 1);   // Преобразуем текст после '=' в число

    if (val < 1 || val > 120) {
        uart1_print("ERR: Value must be between 1 and 120 s\r\n");
        return;
    }

    if (strcmp(key, "R") == 0 || strcmp(key, "r") == 0) {
        dur_red = (uint8_t)val;
    } else if (strcmp(key, "RY") == 0 || strcmp(key, "ry") == 0) {
        dur_red_yellow = (uint8_t)val;
    } else if (strcmp(key, "G") == 0 || strcmp(key, "g") == 0) {
        dur_green = (uint8_t)val;
    } else if (strcmp(key, "GB") == 0 || strcmp(key, "gb") == 0) {
        dur_green_blink = (uint8_t)val;
    } else if (strcmp(key, "Y") == 0 || strcmp(key, "y") == 0) {
        dur_yellow = (uint8_t)val;
    } else {
        uart1_print("ERR: Unknown state code. Valid: R, RY, G, GB, Y\r\n");
        return;
    }

    uart1_print("OK: ");
    print_settings();
}

// Прерывание при получении 1 байта по UART1
ISR(USART1_RX_vect)
{
    char ch = UDR1;

    // Если предыдущая команда ещё не обработана, пропускаем новые символы
    if (cmd_received) return;

    if (ch == '\r' || ch == '\n') {
        if (rx_idx > 0) {
            rx_buf[rx_idx] = '\0';
            rx_idx = 0;
            cmd_received = 1;
        }
    } else if (rx_idx < (RX_BUF_SIZE - 1)) {
        rx_buf[rx_idx++] = ch;
    }
}

void timer0_init(void)
{
    // CTC, предделитель 1024
    TCCR0 = (1 << WGM01) | (1 << CS02) | (1 << CS01) | (1 << CS00);
    OCR0  = (uint8_t)OCR0_VALUE;
    TIMSK |= (1 << OCIE0);
    TCNT0 = 0;
}

// Прерывание таймера каждые 10 мс
ISR(TIMER0_COMP_vect)
{
    static uint8_t btn_debounce_cnt = 0;
    static uint8_t btn_locked       = 0;

    if ((PINB & BTN_MASK) == 0) {
        if (!btn_locked) {
            btn_debounce_cnt++;
            if (btn_debounce_cnt >= DEBOUNCE_TICKS) {
                btn_locked     = 1;
                reset_flag     = 1;
                tick_count     = 0;
                is_half_second = 0;
                return;
            }
        }
    } else {
        btn_debounce_cnt = 0;
        btn_locked       = 0;
    }

    tick_count++;
    if (tick_count >= HALF_SECOND_TICKS) {
        tick_count = 0;
        is_half_second = 1;
    }
}

// Ожидание 0.5 с с мгновенной проверкой команд UART и кнопок
void wait_half_second(void)
{
    while (!is_half_second && !reset_flag) {
        if (cmd_received) {
            process_uart_command();
        }
    }
    is_half_second = 0;
}

// Ожидание интервала из n полусекунд
void wait_n(uint8_t n)
{
    for (uint8_t i = 0; i < n; i++) {
        if (reset_flag) return;
        wait_half_second();
    }
}

int main(void)
{
    DDRE  = 0b00001110; // PE1–PE3 — выходы на светодиоды
    DDRB  = 0x00;       // PB5, PB6 — входы (кнопки)
    PORTB = BTN_MASK;   // Внутренняя подтяжка кнопок

    uart1_init();
    timer0_init();
    sei();

    _delay_ms(500);
    uart1_print("Traffic light started\r\n");
    print_settings();
    uart1_print("Commands: R=<sec>, RY=<sec>, G=<sec>, GB=<sec>, Y=<sec>, INFO\r\n");

    while (1) {
        if (reset_flag) {
            reset_flag = 0;
            uart1_print("Cycle reset by buttons!\r\n");
        }

        // 1. Красный
        PORTE = ST_RED;
        print_state("RED", dur_red);
        wait_n(dur_red * 2);
        if (reset_flag) continue;

        // 2. Красный + жёлтый
        PORTE = ST_RED_YELLOW;
        print_state("RED+YELLOW", dur_red_yellow);
        wait_n(dur_red_yellow * 2);
        if (reset_flag) continue;

        // 3. Зелёный
        PORTE = ST_GREEN;
        print_state("GREEN", dur_green);
        wait_n(dur_green * 2);
        if (reset_flag) continue;

        // 4. Мигающий зелёный (1 Гц = 0.5 с горит + 0.5 с погашен на каждую секунду)
        print_state("GREEN BLINK", dur_green_blink);
        for (uint8_t i = 0; i < dur_green_blink; i++) {
            PORTE = ST_GREEN;
            wait_half_second();
            if (reset_flag) break;

            PORTE = ST_ALL_OFF;
            wait_half_second();
            if (reset_flag) break;
        }
        if (reset_flag) continue;

        // 5. Жёлтый
        PORTE = ST_YELLOW;
        print_state("YELLOW", dur_yellow);
        wait_n(dur_yellow * 2);
        if (reset_flag) continue;
    }
}
