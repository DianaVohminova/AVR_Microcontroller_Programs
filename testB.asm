;Тест-проверка кнопок
.nolist
.include "m128def.inc"
.list

; объявления
.def temp = r16

; Инициализация программы
rjmp Init;

Init:
    ser temp ; РЕ 1-3 - выходы
    out DDRE, temp
    clr temp ; PB 5-6 - входы кнопок
    out DDRB, temp ;

    ser temp ; Сид выключены (лог 1)
    out PortE, temp ;
    ldi temp, 0b01100000; РВ 5-6 - поддтяжка
    out PortB, temp ;

Start:
    in temp, PinB ; Считать состояние кнопок
    andi temp, (1 « PB5) | (1 «< PB6) ; Смотрим биты 5 и 6
    cpi temp, 0 ; Нажаты ли обе кнопки?
    breg ButtonPressed; Если да, зажигаем СИД

    ser temp ; нет, выключаем сид
    out PortE, temp ;
    rimp Start ;
