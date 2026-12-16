; ***************************************************************************
; Name file  : task7_freq.asm
; Author     : Вохминова Д.О. М3О-122СВ-26
; Last edit  : 11.12.2026
; About      : Вариант 7 Программа генерации изменяемой частоты
; ***************************************************************************
.nolist
.include "m128def.inc"
.list

.def temp           = r16
.def Counter        = r17 ; Счетчик тиков до переключения жёлтого
.def Debounce       = r18 ; Счетчик антидребезга
.def SaveSREG       = r19 ; Сохранение SREG
.def PrevButton     = r20 ; Предыдущее стабильное состояние кнопок (0..3)
.def RedHalf        = r21 ; HalfTicks / 10 — полупериод красного
.def RedCnt         = r22 ; Счётчик тиков до переключения красного
.def MulLo          = r23 ; Младший байт умножения
.def MulHi          = r24 ; Старший байт умножения
.def GreenDiv       = r25 ; Счётчик переключений зеленого (0..9)
.def HalfTicks      = r26 ; Полупериод жёлтого индикатора (тиков по 10 мс)
.def LedScr         = r27 ; Регистр для инверсии LED
.def IsReset        = r28 ; Флаг сброса
.def IsIncrement    = r29 ; Флаг инкремента
.def IsDecrement    = r30 ; Флаг декремента

.equ F_CPU = 8000000            ; Тактовая частота 8 МГц
.equ TIMER0_PRESCALER = 1024    ; Предделитель таймера 0
.equ TIMER0_PERIOD_MS = 10      ; Период прерывания 10 мс

; Расчёт начального значения таймера для переполнения
.equ TIMER0_TICKS = (F_CPU / 1000) * TIMER0_PERIOD_MS / TIMER0_PRESCALER
.equ TIMER0_INIT = 256 - TIMER0_TICKS

.equ DEBOUNCE_TICKS   = 3         ; Антидребезг: 3 тика = 30 мс
.equ MULT_FREQ        = 10        ; Красный *10, зелёный /10 от жёлтого
.equ START_TICK_05HZ  = 100       ; Полупериод 0.5 Гц = 1 с = 100 тиков
.equ MIN_HALF         = 20        ; Нижняя граница (красный не успевает ниже)
.equ MAX_HALF         = 150       ; Верхняя граница (чтобы избежать переполнения)

; Таблица векторов прерываний
.org 0x0000
    jmp Init                    ; Reset
    jmp Return                  ; INT0
    jmp Return                  ; INT1
    jmp Return                  ; INT2
    jmp Return                  ; INT3
    jmp Return                  ; INT4
    jmp Return                  ; INT5
    jmp Return                  ; INT6
    jmp Return                  ; INT7
    jmp Return                  ; TIMER2 COMP
    jmp Return                  ; TIMER2 OVF
    jmp Return                  ; TIMER1 CAPT
    jmp Return                  ; TIMER1 COMPA
    jmp Return                  ; TIMER1 COMPB
    jmp Return                  ; TIMER1 OVF
    jmp Return                  ; TIMER0 COMP
    jmp Timer0Int               ; TIMER0 OVF
    jmp Return                  ; SPI, STC
    jmp Return                  ; USART0, RX
    jmp Return                  ; USART0, UDRE
    jmp Return                  ; USART0, TX
    jmp Return                  ; ADC
    jmp Return                  ; EE READY
    jmp Return                  ; ANALOG COMP
    jmp Return                  ; TIMER1 COMPC
    jmp Return                  ; TIMER3 CAPT
    jmp Return                  ; TIMER3 COMPA
    jmp Return                  ; TIMER3 COMPB
    jmp Return                  ; TIMER3 COMPC
    jmp Return                  ; TIMER3 OVF
    jmp Return                  ; USART1, RX
    jmp Return                  ; USART1, UDRE
    jmp Return                  ; USART1, TX
    jmp Return                  ; TWI
    jmp Return                  ; SMP READY

Return:
    reti

; Подпрограмма увеличения частоты на 40%
Mult5DivBy7:    
    ; Умножение на 5
    mov  MulLo, HalfTicks
    clr  MulHi ; Обнуление старшего байта

    lsl  MulLo ; Сдвиг влево младшего байта
    rol  MulHi ; Перенос старшего байта влево (умножение на 2)
    lsl  MulLo
    rol  MulHi ; Умножение на 4
    add  MulLo, HalfTicks ; +1 HalfTicks

    ldi  temp, 0
    adc  MulHi, temp ; + перенос
    ; делим на 7
    ldi  temp, 0
M57_Loop:
    cpi  MulHi, 0 ; Старший разряд равен 0?
    brne M57_Sub  ; Нет, продолжаем деление
    cpi  MulLo, 7 ; Младший разряд равен 7?
    brlo M57_Done ; Остаток от деления меньше, закончили деление
M57_Sub:
    subi MulLo, 7 ; Вычитаем из младшего байта 7
    sbci MulHi, 0 ; из старшего байта вычесть 0 с учетом переноса
    inc  temp     ; Инкремент результата деления
    rjmp M57_Loop
M57_Done:
    mov  HalfTicks, temp ; В HalfTicks остается частное
    ret

; Подпрограмма уменьшения частоты на 40%
Mult5DivBy3:
    mov  MulLo, HalfTicks
    clr  MulHi

    lsl  MulLo ; Умножение на 2 (х2)
    rol  MulHi
    lsl  MulLo ; Умножение на 2 (х4)
    rol  MulHi
    add  MulLo, HalfTicks ; прибавили HalfTicks (х5)

    ldi  temp, 0
    adc  MulHi, temp ; Сохранение переноса в старшем разряде
    ldi  temp, 0
M53_Loop:
    cpi  MulHi, 0 ; Старший разряд равен 0?
    brne M53_Sub  ; Нет, продолжаем деление
    cpi  MulLo, 3 ; Младший разряд равен 3?
    brlo M53_Done ; Остаток от деления меньше, деление завершено
M53_Sub:
    subi MulLo, 3 ; Вычитаем из младшего разряда 3
    sbci MulHi, 0 ; Из старшего вычитаем 0 с флагом переноса
    inc  temp     ; Инкремент частного
    rjmp M53_Loop
M53_Done:
    mov  HalfTicks, temp ; Запись результата деления в HalfTicks
    ret

ComputeRedHalf:
    mov  temp, HalfTicks
    ldi  RedHalf, 0 ; Частное
CRH_Loop:
    cpi  temp, 10 ; Остаток меньше делителя?
    brlo CRH_Done ; да, закончили вычитание

    subi temp, 10 ; Иначе продолжаем
    inc  RedHalf
    rjmp CRH_Loop
CRH_Done:
    cpi  RedHalf, 0
    brne CRH_Save
    ldi  RedHalf, 1              ; минимум 1 тик
CRH_Save:
    mov  RedCnt, RedHalf ; Записываем число тиков до переключения красного
    ret

ComputeGreenHalf:
    clr  GreenDiv
    ret

; Timer0Int — каждые 10 мс
Timer0Int:
    push temp
    in   SaveSREG, SREG

    ldi  temp, TIMER0_INIT
    out  TCNT0, temp

    ; Опрос кнопок
    in   temp, PINB   ; Считали состояние кнопок
    mov  LedScr, temp ; Запись в регистр

    clr  temp                   ; лог 0
    sbrs LedScr, PB5            ; пропустить, если отпущена
    ori  temp, 1                ; иначе, флаг нажатия кнопки 1
    sbrs LedScr, PB6
    ori  temp, 2

    cp temp, PrevButton         ; Совпадает ли значения нажатия текущей кнопки с предыдущей?
    brne RawChanged             ; Нет, нажата другая кнопка, нужно сохранить новое состояние

    ; Да, установка антидребезга
    cpi  Debounce, DEBOUNCE_TICKS
    breq BtnDone                 ; уже стабильно
    inc  Debounce
    cpi  Debounce, DEBOUNCE_TICKS
    brne BtnDone

    ; новое стабильное состояние
    cpi  temp, 3
    breq FireBoth
    cpi  temp, 1
    breq FireInc
    cpi  temp, 2
    breq FireDec
    rjmp BtnDone
FireBoth:
    ldi  IsReset, 1
    rjmp BtnDone
FireInc:
    ldi  IsIncrement, 1
    rjmp BtnDone
FireDec:
    ldi  IsDecrement, 1
    rjmp BtnDone
RawChanged:
    mov  PrevButton, temp
    clr  Debounce
BtnDone:
    ; Желтый + зеленый
    dec  Counter    ; Уменьшаем счетчик
    brne BlinkRed   ; НЕ равно нулю, красный мигает

    ldi  temp, (1 << PE2)   ; Желтый индикатор
    ; Инверсия
    in   LedScr, PORTE
    eor  LedScr, temp
    out  PORTE, LedScr

    mov  Counter, HalfTicks
    inc  GreenDiv ; Увеличение количество тиков мигания зеленого
    cpi  GreenDiv, MULT_FREQ ; Проверка изменения частоты для зеленого
    brne BlinkRed            ; Не равно, переход к красному
    clr  GreenDiv
    ldi  temp, (1 << PE3)        ; зелёный (PE3)
    in   LedScr, PORTE
    eor  LedScr, temp
    out  PORTE, LedScr

BlinkRed:
    dec  RedCnt                  ; Уменьшение счетчика красного
    brne Timer0_Exit             ; Не равен 0, выход из прерывания

    ; Иначе, красный горит
    ldi  temp, (1 << PE1)        ; красный (PE1)
    in   LedScr, PORTE ; Инверсия индикатора
    eor  LedScr, temp
    out  PORTE, LedScr
    mov  RedCnt, RedHalf ; Загрузка количества тиков красного

Timer0_Exit:
    out  SREG, SaveSREG
    pop  temp
    reti

Init:
    ldi  temp, HIGH(RAMEND)
    out  SPH, temp
    ldi  temp, LOW(RAMEND)
    out  SPL, temp

    ldi  temp, (1 << PE1) | (1 << PE2) | (1 << PE3)
    out  DDRE, temp
    ser  temp
    out  PORTE, temp

    clr  temp
    out  DDRB, temp
    ldi  temp, (1 << PB5) | (1 << PB6)
    out  PORTB, temp

    ldi  temp, (1 << CS02) | (1 << CS01) | (1 << CS00)
    out  TCCR0, temp

    ldi  temp, TIMER0_INIT
    out  TCNT0, temp

    ldi  temp, (1 << TOIE0)
    out  TIMSK, temp

    ldi  HalfTicks, START_TICK_05HZ ; Начальное значение частоты 0.5 Гц
    mov  Counter, HalfTicks         ; Загрузка в регистр
    ; Обнуление регистров
    clr  Debounce
    clr  PrevButton
    clr  IsReset
    clr  IsIncrement
    clr  IsDecrement
    clr  GreenDiv
    rcall ComputeRedHalf ; Вызов функции рассчета частоты для красного индикатора

    sei

Start:
    cpi  IsReset, 1 ; Нужен ли сброс?
    breq DoReset    ; Да

    ; Нет, сброс не нужен
    cpi  IsIncrement, 1     ; Нужно увеличить частоту?
    breq DoInc

    cpi  IsDecrement, 1     ; Нужно уменьшить частоту?
    breq DoDec

    rjmp Start ; Цикл

DoReset:
    clr  IsReset    ; Сброс флага
    ldi  HalfTicks, START_TICK_05HZ ; Загрузка начальной частоты
    rjmp Recalc ; Вызов функции пересчета частот для индикаторов

DoInc:
    clr  IsIncrement            ; Сброс флага увеличения частоты
    cpi  HalfTicks, MIN_HALF    ; Сравнение с минимальным порогом
    brsh DoIncOK                ; Если значение больше, переходим к увеличению
    rjmp Start                  ; Иначе, ничего не меняем и возврат в цикл
DoIncOK:
    rcall Mult5DivBy7           ; Вызываем функцию увеличения частоты
    rjmp Recalc                 ; Пересчет частот для индикаторов

DoDec:
    clr  IsDecrement            ; Нужно уменьшение?
    cpi  HalfTicks, MAX_HALF    ; Превышает ли максимальное значение?
    brlo DoDecOK                ; Результат меньше, можно уменьшать частоту 
    rjmp Start                  ; Иначе, возврат в цикл
DoDecOK:
    rcall Mult5DivBy3           ; Вызываем функцию уменьшения частоты

Recalc:
    mov  Counter, HalfTicks      ; перезаряд жёлтого
    rcall ComputeRedHalf         ; пересчёт красного
    rcall ComputeGreenHalf       ; сброс счётчика зелёного
    rjmp Start                   ; возврат в цикл