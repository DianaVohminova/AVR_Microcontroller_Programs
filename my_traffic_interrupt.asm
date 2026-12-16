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

.equ F_CPU = 8000000          ; Тактовая частота 8 МГц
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

    in temp, PinB                      ; Опрос кнопок PB5 и PB6
    andi temp, (1 << PB5) | (1 << PB6) ; Оставляем только биты 5 и 6
    cpi temp, 0                        ; Нажаты ли обе кнопки?
    brne ButtonNotPressed              ; Если результат <> 0, то нажаты НЕ обе кнопки
    
    inc Debounce        ; + 10 мс задержки
    cpi Debounce,  3    ; 30 мс прошло?
    brlo Timer0_Exit0   ; Нет, просто выходим из обработчика
    ldi  IsReset, 1     ; Да, Обе кнопки нажаты
    jmp Timer0_Exit0    ; Выход из обработчика

ButtonNotPressed:
    clr Debounce        ; Обнулить счетчик задержки
    clr IsReset         ; Обнулить флаг сброса от кнопок

; Проверка прошествия полусекунды
Timer0_Exit0:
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
    cpi  IsReset, 1         ; Проверяем, нужен ли сброс
    breq WaitHalf_Exit      ; Если нажаты обе кнопки, необходим сброс

    cpi  IsHalfSecond, 1    ; Прошло ли 0.5 с?
    brne WaitHalf           ; Нет, ждем в цикле WaitHalf
    clr  IsHalfSecond       ; Да, сброс флага
    ldi temp, 0             ; Флаг корректной работы программы
    ret                     ; Выход из подпрограммы

WaitHalf_Exit:
    ldi temp, 1             ; Нужен сброс
    ret                     ;

WaitN:
    call WaitHalf  ; вызов функции ожидания 0.5 с
    cpi temp, 1     ; Нужен ли сброс ?
    breq WaitN_Exit ; Да, выход из подпрограммы
    dec Delay       ; уменьшаем количество оставшихся полуинтервалов
    brne WaitN      ; если Delay не равен 0, ждем в цикле
    ldi temp, 0     ; Флаг корректного завершения подпрограммы
    ret             ; иначе, выход из подпрограммы

WaitN_Exit:
    ldi temp, 1     ; Необходим сброс
    ret             ;

Init:
    ldi temp, HIGH(RAMEND)   ; старший байт = 0x10
    out SPH, temp            ; записываем в SPH
    ldi temp, LOW(RAMEND)    ; младший байт = 0xFF
    out SPL, temp            ; записываем в SPL

    ldi temp, 0b00001110  ; PE1-3 — выходы
    out DDRE, temp        ;

    ldi temp, 0b00000000  ; PB5, PB6 — входы
    out DDRB, temp        ;

    ldi temp, 0b01100000  ; подтяжка на PB5, PB6
    out PortB, temp       ;

    ldi temp, 0b00000111  ; T/C0, предделитель 1024
    out TCCR0, temp       ;

    ldi temp, TIMER0_INIT ; Начальное значение таймера (отсчет до переполнения)
    out TCNT0, temp       ;

    ldi temp, 0b00000001  ; TOIE0 - установка бита разрешения прерывания таймера
    out TIMSK, temp       ; по переполнению

    ldi TickCount, 0        ; Количество тиков
    ldi IsHalfSecond, 0     ; Флаг прошествия 0.5 с
    ldi IsReset, 0          ; Флаг сброса по нажатию двух кнопок одновременно

    sei                     ; установить бит разрешения прерывания

Start:
    ; Проверяем, отпущены ли кнопки
    in   temp, PinB                     ; Читаем состояние порта B
    andi temp, (1 << PB5) | (1 << PB6)  ; Сохраняем 5 и 6 бит
    brne Buttons_Released               ; Хотя бы одна отпущена
    rjmp Start                          ; Обе нажаты — ждём отпускания

Buttons_Released:
    cli                     ; Запрет прерываний
    clr  TickCount          ; Обнуляем счётчик тиков только после отпускания кнопок
    clr  IsHalfSecond       ; Обнуляем флаг 0.5 с
    ldi  temp, TIMER0_INIT  ; Перезагружаем таймер с нуля
    out  TCNT0, temp        ;
    sei                     ;

    ; Красный — 14 с
    ldi temp, 0b11111101    ; 1 - кр 2- ж 3-з
    out PortE, temp         ;
    ldi Delay, 28           ; 14 c
    call WaitN              ; вызов функции ожидания 14 с
    cpi  temp, 1            ; Проверяем, нужно ли делать сброс?
    breq HandleReset        ; Да, переход на метку сброса

    ; Красный + жёлтый — 2 с
    ldi temp, 0b11111001    ; Низкий уровень на кр и желтом
    out PortE, temp         ;
    ldi Delay, 4            ; 2 с
    call WaitN             ; вызов функции ожидания 2 с
    cpi  temp, 1           ; Проверяем, нужно ли делать сброс?
    breq HandleReset       ; Да, переход на метку сброса

    ; Зелёный — 10 с
    ldi temp, 0b11110111    ; Низкий уровень на зеленом
    out PortE, temp         ;
    ldi Delay, 20           ; 10 c
    call WaitN              ; вызов функции ожидания 10 с
    cpi  temp, 1            ; Проверяем, нужно ли делать сброс?
    breq HandleReset        ; Да, переход на метку сброса

    ; Мигающий зелёный — 4 с
    ldi Counter, 4
FlashLoop:
    ldi temp, 0b11110111    ; Низкий уровень на зеленом
    out PortE, temp         ;
    call WaitHalf           ; вызов функции ожидания 0.5 с
    cpi  temp, 1            ; Проверяем, нужно ли делать сброс?
    breq HandleReset        ; Да, переход на метку сброса

    ldi temp, 0b11111111    ; СИД не горят
    out PortE, temp         ;
    call WaitHalf           ; вызов функции ожидания 0.5 с
    cpi  temp, 1            ; Проверяем, нужно ли делать сброс?
    breq HandleReset        ; Да, переход на метку сброса

    dec Counter             ; Уменьшение количества оставшихся миганий
    brne FlashLoop          ; пока Counter <> 0, возвращаемся в цикл

    ; Жёлтый — 2 с
    ldi temp, 0b11111011    ; Низкий уровень на желтом
    out PortE, temp         ;
    ldi Delay, 4            ; 2 c
    call WaitN              ; вызов функции ожидания 2с
    cpi  temp, 1            ; Проверяем, нужно ли делать сброс?
    breq HandleReset        ; Да, переход на метку сброса

    rjmp Start              ; Возврат к началу цикла

HandleReset:
    clr  IsReset            ; Сброс флага сброса от кнопок
    rjmp Start              ; Переход на начало цикла
