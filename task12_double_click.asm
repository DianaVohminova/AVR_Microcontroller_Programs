; ***************************************************************************
; Name file  : task12_double_click.asm
; Author     : Вохминова Д.О. М3О-122СВ-26
; Last edit  : 04.12.2026
; About      : Вариант 12 Программа, выявляющая двойные нажатия на кнопки
; ***************************************************************************
.nolist
.include "m128def.inc"
.list

.def temp           = r16       ; Временный регистр
.def IsDoubleClick  = r17       ; Флаг наличия двойного клика
.def Btn1Ticks      = r18       ; Счётчик тиков удержания кнопки 1
.def Btn2Ticks      = r19       ; Счётчик тиков удержания кнопки 2
.def SaveSREG       = r20       ; Сохранение SREG
.def SaveButton     = r21       ; Регистр состояния кнопок
.def IntervalCnt1   = r22       ; Счётчик интервала для кнопки 1
.def IntervalCnt2   = r23       ; Счётчик интервала для кнопки 2
.def LedTimer       = r24       ; Таймер горения LED (в 100-мс тиках)
.def LedColor       = r25       ; Цвет LED: 0=выкл, 1=красный, 2=зелёный, 3=жёлтый
.def LedDiv         = r26       ; Делитель 10 мс -> 100 мс для LED
.def DebouncedBtn   = r27       ; Стабильное состояние кнопок
.def Debounce       = r28       ; Счётчик антидребезга
.def PrevBtnRaw     = r29       ; Предыдущее «сырое» состояние PINB 

; Состояния кнопок
.equ F_BTN1_PRESS    = 0        ; Кнопка 1 была нажата
.equ F_BTN1_FIRST    = 1        ; Был первый клик кнопки 1
.equ F_BTN1_WAITING  = 2        ; Ожидаем второй клик кнопки 1
.equ F_BTN2_PRESS    = 3        ; Кнопка 2 была нажата
.equ F_BTN2_FIRST    = 4        ; Был первый клик кнопки 2
.equ F_BTN2_WAITING  = 5        ; Ожидаем второй клик кнопки 2

; Константы
.equ INTERVAL_500MS   = 50      ; 0.5 с
.equ MAX_WAIT_TICKS   = 100     ; 1 с максимальное ожидание второго клика
.equ LED_3SEC_TICKS   = 30      ; 3 с 
.equ LED_1SEC_TICKS   = 10      ; 1 с
.equ LED_TICK_DIV     = 10      ; 100 мс
.equ DEBOUNCE_TICKS   = 3       ; 30 мс антидребезга
.equ HOLD_1SEC_TICKS  = 100     ; 1 с = 100 тиков по 10 мс

.equ F_CPU = 8000000
.equ TIMER0_PRESCALER = 1024
.equ TIMER0_PERIOD_MS = 10
.equ TIMER0_TICKS = (F_CPU / 1000) * TIMER0_PERIOD_MS / TIMER0_PRESCALER
.equ TIMER0_INIT = 256 - TIMER0_TICKS

; Таблица векторов прерываний
.org 0x0000
    jmp Init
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

; Обработчик прерывания Timer0 (каждые 10 мс)
Timer0Int:
    push temp
    in   SaveSREG, SREG

    ldi  temp, TIMER0_INIT
    out  TCNT0, temp

    ; Антидребезг
    in   temp, PINB
    andi temp, (1 << PB5) | (1 << PB6)
    cp   temp, PrevBtnRaw ; Поменялось ли состояние с предыдущим состоянием кнопок?
    breq T0_Stable ; Не поменялось - состояние стабильно

    mov  PrevBtnRaw, temp ; Иначе, запоминаем новое состояние
    clr  Debounce ; Сброс счетчика антидребезга
    rjmp T0_ButtonsDone ; Переход к счетчику 

T0_Stable:
    cpi  Debounce, DEBOUNCE_TICKS ; Прошло ли время антидребезга?
    brsh T0_ButtonsDone 
    inc  Debounce ; Нет, увеличиваем счетчик
    cpi  Debounce, DEBOUNCE_TICKS ; Проверяем теперь
    brne T0_ButtonsDone
    mov  DebouncedBtn, temp ; Время антидребезга прошло, запоминаем стабильное состояние кнопок

T0_ButtonsDone:
    ; Счётчик удержания кнопки 1
    sbrc DebouncedBtn, PB5          ; пропустить, если бит 0 (нажата)
    rjmp T0_Btn1NotPressed

    cpi  Btn1Ticks, HOLD_1SEC_TICKS ; Прошла 1 секунда?
    brsh T0_Btn1NotPressed ; Если дольше 1 с, кнопка отпущена
    inc  Btn1Ticks         ; Иначе, увеличиваем счетчик тиков
T0_Btn1NotPressed:
    ; Счётчик удержания кнопки 2
    sbrc DebouncedBtn, PB6
    rjmp T0_Btn2NotPressed
    cpi  Btn2Ticks, HOLD_1SEC_TICKS
    brsh T0_Btn2NotPressed
    inc  Btn2Ticks
T0_Btn2NotPressed:
    ; Интервалы между кликами
    sbrs SaveButton, F_BTN1_WAITING ; Ожидается ли второй клик кнопки 1?
    rjmp T0_Int2                    ; Нет
    inc  IntervalCnt1               ; Да, увеличиваем счетчик тиков в интервале между нажатиями
T0_Int2:
    sbrs SaveButton, F_BTN2_WAITING ; Ожидается ли второй клик кнопки 2?
    rjmp T0_Led                     ; нет, переход к индикаторам
    inc  IntervalCnt2               ; да, увеличение счетчика тиков между интервалами

T0_Led:
    cpi  LedColor, 0 ; Не горят светодиоды
    breq T0_LedOff
    inc  LedDiv      ; Иначе, увеличивается делитель
    cpi  LedDiv, LED_TICK_DIV ; Прошло ли 100 мс?
    brlo T0_Exit ; Еще нет

    ; Прошли 100 мс
    clr  LedDiv ; Сброс
    dec  LedTimer ; Время горения индикатора уменьшается
    brne T0_Exit  ; Время горения не вышло - просто выходим из прерывания

    clr  LedColor ; Иначе, время вышло, выключение индикаторов
    ser  temp
    out  PORTE, temp
    rjmp T0_Exit

T0_LedOff:
    clr  LedDiv

T0_Exit:
    out  SREG, SaveSREG
    pop  temp
    reti

; Инициализация
Init:
    ldi  temp, HIGH(RAMEND)
    out  SPH, temp
    ldi  temp, LOW(RAMEND)
    out  SPL, temp

    ; СИД на PE1-PE3 — выходы, выключены (лог. 1)
    ldi  temp, (1 << PE1) | (1 << PE2) | (1 << PE3)
    out  DDRE, temp
    ser  temp
    out  PORTE, temp

    ; Кнопки на PB5, PB6 — входы с подтяжкой
    clr  temp
    out  DDRB, temp
    ldi  temp, (1 << PB5) | (1 << PB6)
    out  PORTB, temp

    ; Таймер 0
    ldi  temp, (1 << CS02) | (1 << CS01) | (1 << CS00)
    out  TCCR0, temp
    ldi  temp, TIMER0_INIT
    out  TCNT0, temp
    ldi  temp, (1 << TOIE0)
    out  TIMSK, temp

    ; Обнуление регистров
    clr  Btn1Ticks
    clr  Btn2Ticks
    clr  IntervalCnt1
    clr  IntervalCnt2
    clr  LedTimer
    clr  LedColor
    clr  LedDiv
    clr  IsDoubleClick
    clr  SaveButton
    clr  Debounce

    ; Стабильное состояние: кнопки отпущены
    ser  temp
    mov  DebouncedBtn, temp
    mov  PrevBtnRaw, temp

    sei

Start:
    rcall ProcessButton1 ; Подпрограмма обработки первой кнопки
    rcall ProcessButton2 ; Подпрограмма обработки второй кнопки
    rcall UpdateLED      ; Подпрограмма обновления состояние кнопок
    rjmp Start

; Обработка кнопки 1
ProcessButton1:
    sbrc DebouncedBtn, PB5          ; Кнопка нажата? (устойчивое состояние)
    rjmp Btn1_CurrentReleased       ; Нет

    ; Кнопка 1 нажата 
    sbrs SaveButton, F_BTN1_PRESS
    rjmp Btn1_PressEdge ; Если флаг не установлен
    rjmp Btn1_CheckTimeout ; Если флаг установлен, переходим к проверке таймаута

Btn1_CurrentReleased:
    ; Кнопка 1 отпущена 
    sbrs SaveButton, F_BTN1_PRESS ; Стоит ли флаг нажатия?
    rjmp Btn1_CheckTimeout ; Нет, проверить таймаут
    rjmp Btn1_ReleaseEdge 

Btn1_PressEdge:
    sbr  SaveButton, (1 << F_BTN1_PRESS) ; Установить флаг нажатия
    cbr  SaveButton, (1 << F_BTN1_WAITING)  ; второй клик — остановить интервал
    clr  Btn1Ticks
    rjmp Btn1_CheckTimeout

Btn1_ReleaseEdge:
    cbr  SaveButton, (1 << F_BTN1_PRESS)
    cpi  Btn1Ticks, HOLD_1SEC_TICKS ; Прошло ли 1 секунда?
    brsh Btn1_Reset ; Прошло польше времени - сброс
    
    sbrs SaveButton, F_BTN1_FIRST ; Это второй клик?
    rjmp Btn1_FirstRelease

    ; Второй клик — проверяем интервал
    cpi  IntervalCnt1, INTERVAL_500MS
    brsh Btn1_Yellow ; Если время превышено - загорается желтый индикатор

    ; Двойной клик
    ldi  IsDoubleClick, 1
    ldi  LedColor, 1 ; Цвет индикатора Красный
    ldi  LedTimer, LED_3SEC_TICKS ; Время горения 3 с
    clr  LedDiv ; Обнуляется делитель
    rjmp Btn1_Reset ; Переход к сбросу кнопки 1

Btn1_FirstRelease:
    sbr  SaveButton, (1 << F_BTN1_FIRST) | (1 << F_BTN1_WAITING)
    clr  IntervalCnt1
    rjmp Btn1_CheckTimeout

Btn1_Yellow:
    ldi  LedColor, 2 ; Установка желтого цвета
    ldi  LedTimer, LED_1SEC_TICKS ; Время работы индикатора 1 с
    clr  LedDiv
    rjmp Btn1_Reset

Btn1_Reset:
    cbr  SaveButton, (1 << F_BTN1_PRESS) | (1 << F_BTN1_FIRST) | (1 << F_BTN1_WAITING) ; Сброс регистров
    clr  Btn1Ticks 
    clr  IntervalCnt1
    ret

Btn1_CheckTimeout:
    sbrs SaveButton, F_BTN1_WAITING ; Кнопка в состоянии ожидания второго нажатия?
    ret ; Нет, выходим
    cpi  IntervalCnt1, MAX_WAIT_TICKS ; Да, проверяем интервал между нажатиями
    brlo Btn1_Ret ; Если есть время, выходим из подпрограммы
    cbr  SaveButton, (1 << F_BTN1_FIRST) | (1 << F_BTN1_WAITING) ; Если время истекло, сбрасываем биты
    clr  IntervalCnt1 ; Очищаем счетчик интервалов
Btn1_Ret:
    ret

; Обработка кнопки 2
ProcessButton2:
    sbrc DebouncedBtn, PB6
    rjmp Btn2_CurrentReleased

    ; --- Кнопка 2 нажата ---
    sbrs SaveButton, F_BTN2_PRESS
    rjmp Btn2_PressEdge
    rjmp Btn2_CheckTimeout

Btn2_CurrentReleased:
    ; --- Кнопка 2 отпущена ---
    sbrs SaveButton, F_BTN2_PRESS
    rjmp Btn2_CheckTimeout
    rjmp Btn2_ReleaseEdge

Btn2_PressEdge:
    sbr  SaveButton, (1 << F_BTN2_PRESS)
    cbr  SaveButton, (1 << F_BTN2_WAITING)
    clr  Btn2Ticks
    rjmp Btn2_CheckTimeout

Btn2_ReleaseEdge:
    cbr  SaveButton, (1 << F_BTN2_PRESS)
    cpi  Btn2Ticks, HOLD_1SEC_TICKS
    brsh Btn2_Reset
    sbrs SaveButton, F_BTN2_FIRST
    rjmp Btn2_FirstRelease

    cpi  IntervalCnt2, INTERVAL_500MS
    brsh Btn2_Yellow

    ldi  IsDoubleClick, 1
    ldi  LedColor, 3 ; Зеленый
    ldi  LedTimer, LED_3SEC_TICKS
    clr  LedDiv
    rjmp Btn2_Reset

Btn2_FirstRelease:
    sbr  SaveButton, (1 << F_BTN2_FIRST) | (1 << F_BTN2_WAITING)
    clr  IntervalCnt2
    rjmp Btn2_CheckTimeout

Btn2_Yellow:
    ldi  LedColor, 2
    ldi  LedTimer, LED_1SEC_TICKS
    clr  LedDiv
    rjmp Btn2_Reset

Btn2_Reset:
    cbr  SaveButton, (1 << F_BTN2_PRESS) | (1 << F_BTN2_FIRST) | (1 << F_BTN2_WAITING)
    clr  Btn2Ticks
    clr  IntervalCnt2
    ret

Btn2_CheckTimeout:
    sbrs SaveButton, F_BTN2_WAITING
    ret
    cpi  IntervalCnt2, MAX_WAIT_TICKS
    brlo Btn2_Ret
    cbr  SaveButton, (1 << F_BTN2_FIRST) | (1 << F_BTN2_WAITING)
    clr  IntervalCnt2
Btn2_Ret:
    ret

; Обновление состояния LED
UpdateLED:
    cpi  LedColor, 0 ; Индикаторы выключены
    breq LED_Off

    in   temp, PORTE
    cpi  LedColor, 1 ; Красный
    brne LED_NotRed ; Нет, проверяем зеленый
    cbr  temp, (1 << PE1) ; Иначе зажигаем Красный
    rjmp LED_Write

LED_NotRed:
    cpi  LedColor, 3 ; Зеленый?
    brne LED_NotGreen
    cbr  temp, (1 << PE3) ; Иначе зажигаем зеленый
    rjmp LED_Write

LED_NotGreen:
    cpi  LedColor, 2; Желтый
    brne LED_Off
    cbr  temp, (1 << PE2)
    rjmp LED_Write

LED_Off:
    ser  temp
LED_Write:
    out  PORTE, temp
    ret