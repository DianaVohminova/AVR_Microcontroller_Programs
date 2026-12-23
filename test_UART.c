#ifndef F_CPU
#define F_CPU 8000000UL
#endif

#include <avr/io.h>
#include <util/delay.h>

#define BAUD 9600

// Инициализация UART1
void uart1_init(void)
{
    UCSR1B = 0x00;                  //Отключаем USART1 перед настройкой

    // Формат кадра: 8 бит данных, 1 стоп-бит, без чётности
    UCSR1C = (1 << UCSZ11) | (1 << UCSZ10);

    unsigned int ubrr = (F_CPU / (16UL * BAUD)) - 1; // Скорость
    UBRR1H = (unsigned char)(ubrr >> 8);
    UBRR1L = (unsigned char)ubrr;

    UCSR1B = (1 << TXEN1) | (1 << RXEN1);     // Включаем передатчик и приёмник
}

//Отправка одного символа
void uart1_transmit(unsigned char data)
{
    while (!(UCSR1A & (1 << UDRE1)));  // ждём освобождения буфера
    UDR1 = data;
}

// Отправка строки
void uart1_print(const char *str)
{
    while (*str) {
        uart1_transmit(*str++);
    }
}

int main(void)
{
    uart1_init();                             // Инициализация UART
    _delay_ms(1000);                          // Задержка 1 с перед выводом в консоль
    uart1_print("Hello from ATmega128!\r\n"); // Вывод сообщения в консоль

    while (1) {
        // бесконечный цикл
    }
}