testC.txt

.nolist
.include "m128def.inc"
.list

.def temp           = r16
.def Counter        = r17   ; Счетчик миганий зеленого света светофора
.def Delay          = r18   ; Счетчик длительности работы светофора
.def TickCount      = r19   ; Счетчик тиков таймера
.def IsHalfSecond   = r20   ; Флаг прошествия полусекунды
.def SaveSREG       = r21   ; Регистр сохранения состояния SREG
.def IsReset        = r22   ; Флаг сброса при одновременном нажатии обеих кнопок
.def Debounce       = r23   ; Счетчик задержки для устранения дребезга

.equ F_CPU = 8000000          ; Тактовая частота 4 МГц
.equ TIMER0_PRESCALER = 1024  ; Предделитель таймера 0
.equ TIMER0_PERIOD_MS = 10    ; Желаемый период прерывания (мс)

; Количество тактов за период
.equ TIMER0_TICKS = (F_CPU / 1000) * TIMER0_PERIOD_MS / TIMER0_PRESCALER
.equ TIMER0_INIT = 256 - TIMER0_TICKS ; начальное значение таймера (отсчет до переполнения)

.org 0x0000
    jmp Init                ; Reset
    jmp Return              ; INT0
    jmp Return              ; INT1
    jmp Return              ; INT2
    jmp Return              ; INT3
    jmp Return              ; INT4
    jmp Return              ; INT5
    jmp Return              ; INT6
    jmp Return              ; INT7
    jmp Return              ; TIMER2 COMP
    jmp Return              ; TIMER2 OVF
    jmp Return              ; TIMER1 CAPT
    jmp Return              ; TIMER1 COMPA
    jmp Return              ; TIMER1 COMPB
    jmp Return              ; TIMER1 OVF
    jmp Return              ; TIMER0 COMP
    jmp Timer0Int           ; TIMER0 OVF
    jmp Return              ; SPI, STC
    jmp Return              ; USART0, RX
    jmp Return              ; USART0, UDRE
    jmp Return              ; USART0, TX
    jmp Return              ; ADC
    jmp Return              ; EE READY
    jmp Return              ; ANALOG COMP
    jmp Return              ; TIMER1 COMPC
    jmp Return              ; TIMER3 CAPT
    jmp Return              ; TIMER3 COMPA
    jmp Return              ; TIMER3 COMPB
    jmp Return              ; TIMER3 COMPC
    jmp Return              ; TIMER3 OVF
    jmp Return              ; USART1, RX
    jmp Return              ; USART1, UDRE
    jmp Return              ; USART1, TX
    jmp Return              ; TWI
    jmp Return              ; SMP READY

Return:
    reti                                ; Выход с разрешением прерываний

; Обработчик прерываний таймера
Timer0Int:
    push temp                           ; Сохранение старого значения temp в стек
    in   SaveSREG, SREG                 ; Сохранение контекста в SaveSREG

    ldi  temp, TIMER0_INIT              ; Установка начального значения таймера
    out  TCNT0, temp                    ; Загрузка начального значения в TCNT0

    inc  TickCount          ; Увеличиваем количество тиков
    cpi  TickCount, 50      ; Прошло ли 0.5 с?
    brlo Timer0_Exit        ; нет, просто выход из обработчика

    ldi  TickCount, 0       ; Да, обнуляем счетчик тиков
    ldi  IsHalfSecond, 1    ; Устанавливаем флаг прошествия 0.5 с

; Выход из обработчика
Timer0_Exit:
    out  SREG, SaveSREG     ; Восстанавливаем SREG
    pop  temp               ; Восстанавливаем temp из стека
    reti                    ; Возврат из обработчика прерывания
 
WaitHalf:
    cpi  IsHalfSecond, 1    ; Прошло ли 0.5 с?
    brne WaitHalf           ; Нет, ждем в цикле WaitHalf
    clr  IsHalfSecond       ; Да, сброс флага
    ret                     ; Выход из подпрограммы

WaitN:
    call WaitHalf  ; вызов функции ожидания 0.5 с
    dec Delay       ; уменьшаем количество оставшихся полуинтервалов
    brne WaitN      ; если Delay не равен 0, ждем в цикле
    ret             ; иначе, выход из подпрограммы

Init:
    ldi temp, HIGH(RAMEND)   ; старший байт = 0x10
    out SPH, temp            ; записываем в SPH
    ldi temp, LOW(RAMEND)    ; младший байт = 0xFF
    out SPL, temp            ; записываем в SPL

    ldi temp, 0b00001110  ; PE1-3 — выходы
    out DDRE, temp        ;

    ldi temp, 0b00000111  ; T/C0, предделитель 1024
    out TCCR0, temp       ;

    ldi temp, TIMER0_INIT ; Начальное значение таймера (отсчет до переполнения)
    out TCNT0, temp       ;

    ldi temp, 0b00000001  ; TOIE0 - установка бита разрешения прерывания таймера
    out TIMSK, temp       ; по переполнению

    ldi TickCount, 0        ; Количество тиков
    ldi IsHalfSecond, 0     ; Флаг прошествия 0.5 с

    sei                     ; установить бит разрешения прерывания

Start:
    ldi temp, 0b11111101    ; красный горит
    out PortE, temp         ;
    ldi Delay, 8           ; 4 c
    call WaitN              ; вызов функции ожидания 4 с

    ser temp    ; красный не горит
    out PortE, temp         ;
    ldi Delay, 8           ; 4 c
    call WaitN              ; вызов функции ожидания 4 с

    jmp Start ;
   

testC.txt. На экране.
Далее 