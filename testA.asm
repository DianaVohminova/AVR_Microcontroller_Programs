; Тест- проверка работоспособности сид
.nolist
.include "m128def.inc"
.list

.def temp = r16

; Инициализация программы
rjmp Init;

Init:
    ser temp ;
    out DDRE, temp ; PE 0 - 7 выходы

    ser temp ;
    out PortE, temp ; Все выходы порта Е выключены

Start:
    cbi PortE, 1 ; Включение светодиодов
    sbi PortE, 2 ;
    cbi PortE, 3 ; 
    rjmp Start ; Возврат к Start