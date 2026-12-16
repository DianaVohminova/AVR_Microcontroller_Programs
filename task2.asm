.nolist
.include "m128def.inc"
.list

;======================================================================
; Определения регистров
;======================================================================
.def temp           = r16       ; Временный регистр
.def CounterL       = r17       ; Младший байт счётчика (0-999)
.def CounterH       = r18       ; Старший байт счётчика (всегда 0-3)
.def Btn1Ticks      = r19       ; Счётчик тиков удержания кнопки 1
.def Btn2Ticks      = r20       ; Счётчик тиков удержания кнопки 2
.def SaveSREG       = r21       ; Сохранение SREG
.def IsIncrement    = r22       ; Флаг: нужно увеличить счётчик
.def IsDecrement    = r23       ; Флаг: нужно уменьшить счётчик
.def IsReset        = r24       ; Флаг: нужен сброс счётчика
.def SaveButton     = r25       ; Регистр состояния кнопок

;======================================================================
; Константы
;======================================================================
.equ F_CPU = 8000000            ; Тактовая частота 8 МГц
.equ TIMER0_PRESCALER = 1024    ; Предделитель таймера 0
.equ TIMER0_PERIOD_MS = 10      ; Период прерывания 10 мс

; Расчёт начального значения таймера для переполнения
.equ TIMER0_TICKS = (F_CPU / 1000) * TIMER0_PERIOD_MS / TIMER0_PRESCALER
.equ TIMER0_INIT = 256 - TIMER0_TICKS

; Константы для обработки кнопок
.equ DEBOUNCE_TICKS = 3         ; Антидребезг: 3 тика = 30 мс
.equ HOLD_1SEC_TICKS = 100      ; 1 секунда = 100 тиков по 10 мс

;======================================================================
; Таблица векторов прерываний
;======================================================================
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

;======================================================================
; Обработчик прерывания Timer0 (каждые 10 мс)
;======================================================================
Timer0Int:
    push temp
    in   SaveSREG, SREG

    ;--- Перезагрузка таймера ---
    ldi  temp, TIMER0_INIT
    out  TCNT0, temp

    ;--- Опрос кнопок ---
    in   temp, PINB
    mov  SaveButton, temp       ; Сохраняем состояние кнопок

    ;--- Проверка одновременного нажатия (приоритет 1) ---
    andi temp, (1 << PB5) | (1 << PB6)
    cpi  temp, 0                ; Обе кнопки нажаты (оба бита = 0)?
    brne CheckButtons           ; Нет, проверяем по отдельности

    ;--- Обе кнопки нажаты ---
    ldi  IsReset, 1             ; Устанавливаем флаг сброса
    clr  Btn1Ticks              ; Обнуляем счётчики кнопок
    clr  Btn2Ticks
    rjmp Timer0_Exit

CheckButtons:
    ;--- Обработка кнопки 1 (PB5) ---
    mov  temp, SaveButton
    sbrs temp, PB5              ; Если PB5 = 1 (отпущена), пропускаем
    rjmp Btn1_Pressed           ; Нажата, обрабатываем нажатие

    ; Кнопка 1 отпущена
    clr  Btn1Ticks
    rjmp CheckBtn2

Btn1_Pressed:
    ; Кнопка 1 нажата
    inc  Btn1Ticks
    cpi  Btn1Ticks, DEBOUNCE_TICKS
    brlo CheckBtn2              ; Ещё не прошёл антидребезг

    cpi  Btn1Ticks, HOLD_1SEC_TICKS
    brlo CheckBtn2              ; Ещё не прошла 1 секунда

    ; Прошла 1 секунда удержания
    ldi  IsIncrement, 1
    clr  Btn1Ticks

CheckBtn2:
    ;--- Обработка кнопки 2 (PB6) ---
    mov  temp, SaveButton
    sbrs temp, PB6
    rjmp Btn2_Pressed

    ; Кнопка 2 отпущена
    clr  Btn2Ticks
    rjmp Timer0_Exit

Btn2_Pressed:
    ; Кнопка 2 нажата
    inc  Btn2Ticks
    cpi  Btn2Ticks, DEBOUNCE_TICKS
    brlo Timer0_Exit

    cpi  Btn2Ticks, HOLD_1SEC_TICKS
    brlo Timer0_Exit

    ; Прошла 1 секунда удержания
    ldi  IsDecrement, 1
    clr  Btn2Ticks

Timer0_Exit:
    out  SREG, SaveSREG
    pop  temp
    reti

;======================================================================
; Инициализация
;======================================================================
Init:
    ;--- Настройка стека ---
    ldi  temp, HIGH(RAMEND)
    out  SPH, temp
    ldi  temp, LOW(RAMEND)
    out  SPL, temp

    ;--- Настройка порта светодиодов (PE1-PE3) ---
    ldi  temp, (1 << PE1) | (1 << PE2) | (1 << PE3)
    out  DDRE, temp             ; PE1-PE3 — выходы
    ser  temp                   ; Все биты = 1
    out  PORTE, temp            ; Гасим все светодиоды (активный низкий уровень)

    ;--- Настройка порта кнопок (PB5, PB6) ---
    clr  temp
    out  DDRB, temp             ; PB5, PB6 — входы
    ldi  temp, (1 << PB5) | (1 << PB6)
    out  PORTB, temp            ; Подтягивающие резисторы

    ;--- Настройка Timer0 ---
    ldi  temp, (1 << CS02) | (1 << CS01) | (1 << CS00)
    out  TCCR0, temp            ; Предделитель 1024

    ldi  temp, TIMER0_INIT
    out  TCNT0, temp

    ;--- Разрешение прерывания Timer0 ---
    ldi  temp, (1 << TOIE0)
    out  TIMSK, temp

    ;--- Инициализация переменных ---
    clr  CounterL               ; Счётчик = 0
    clr  CounterH
    clr  Btn1Ticks
    clr  Btn2Ticks
    clr  IsIncrement
    clr  IsDecrement
    clr  IsReset

    sei                         ; Глобальное разрешение прерываний

;======================================================================
; Основной цикл
;======================================================================
Start:
    ;--- Проверка флага сброса ---
    cpi  IsReset, 1
    brne CheckIncrement

    ;--- Сброс счётчика ---
    clr  CounterL
    clr  CounterH
    clr  IsReset
    clr IsIncrement
    clr IsDecrement
    rjmp UpdateLEDs

CheckIncrement:
    ;--- Проверка флага инкремента ---
    cpi  IsIncrement, 1
    brne CheckDecrement

    ;--- Увеличение счётчика (упрощённый способ) ---
    clr  IsIncrement

    ; Шаг 1: Инкремент младшего байта
    inc  CounterL               ; Увеличиваем CounterL на 1
    brne SkipHighInc            ; Если не стал 0 (не было переполнения) — пропускаем
    inc  CounterH               ; Иначе (было 255, стало 0) — увеличиваем CounterH
SkipHighInc:

    ; Шаг 2: Проверка, не превысили ли мы 999
    ; Логика: сравниваем старший байт, затем младший
    ldi  temp, high(999)        ; temp = 3 (старший байт числа 999)
    cp   CounterH, temp         ; Сравниваем CounterH с 3
    brlo UpdateLEDs             ; Если CounterH < 3 → точно < 999
    brne LimitReached           ; Если CounterH > 3 → точно > 999
    ; Если CounterH = 3, нужно проверить младший байт
    ldi  temp, low(999)         ; temp = 231 (младший байт числа 999)
    cp   CounterL, temp         ; Сравниваем CounterL с 231
    brlo UpdateLEDs             ; Если CounterL < 231 → < 999
    breq UpdateLEDs             ; Если CounterL = 231 → ровно 999
    ; Иначе CounterL > 231 при CounterH = 3 → > 999

LimitReached:
    ; Ограничиваем значение счётчика до 999
    ldi  CounterL, low(999)     ; CounterL = 231
    ldi  CounterH, high(999)    ; CounterH = 3
    rjmp UpdateLEDs

CheckDecrement:
    ;--- Проверка флага декремента ---
    cpi  IsDecrement, 1
    brne UpdateLEDs

    ;--- Уменьшение счётчика (упрощённый способ) ---
    clr  IsDecrement

    ; Проверка: счётчик уже 0?
    tst  CounterH               ; Проверяем старший байт
    brne DoDecrement            ; Если != 0, точно не ноль
    tst  CounterL               ; Проверяем младший байт
    breq UpdateLEDs             ; Если оба = 0, счётчик = 0

DoDecrement:
    ; Декремент 16-битного числа
    subi  CounterL, 1               ; Уменьшаем младший байт
    brcc SkipHighDec            ; Если результат >= 0 (не было заёма), пропускаем
    dec  CounterH               ; Иначе (было 0, стало 255) — уменьшаем старший байт
SkipHighDec:

UpdateLEDs:
    ;--- Двоичное отображение (альтернативный способ) ---
    
    ; Начинаем со всех СИДов погашенных (все биты = 1)
    ldi  temp, 0xFF
    
    ; Проверяем бит 0 счётчика
    sbrc CounterL, 0            ; Если бит 0 = 0, пропускаем следующую инструкцию
    cbr  temp, (1 << PE1)       ; Иначе сбрасываем бит PE1 (зажигаем СИД)
    
    ; Проверяем бит 1 счётчика
    sbrc CounterL, 1
    cbr  temp, (1 << PE2)
    
    ; Проверяем бит 2 счётчика
    sbrc CounterL, 2
    cbr  temp, (1 << PE3)
    
    ; Выводим результат
    out  PORTE, temp
    
    rjmp Start

CheckRange1:
    ;--- Определение диапазона (упрощённый способ) ---
    ; Сначала проверяем старший байт
    ; Если CounterH > 0, то число >= 256 → точно >= 100
    tst  CounterH
    brne ShowLED3               ; Если CounterH != 0 → диапазон 100-999

    ; Если CounterH = 0, смотрим только на CounterL
    ; CounterL содержит значение от 0 до 255
    cpi  CounterL, 10           ; Сравниваем CounterL с 10
    brlo ShowLED1               ; Если CounterL < 10 → диапазон 1-9

    cpi  CounterL, 100          ; Сравниваем CounterL с 100
    brlo ShowLED2               ; Если CounterL < 100 → диапазон 10-99

    ; Иначе CounterL >= 100 → диапазон 100-999
    rjmp ShowLED3

ShowLED1:
    ; Диапазон 1-9: зажигаем PE1
    ldi  temp, 0b11111101       ; PE1 = 0, остальные = 1
    out  PORTE, temp
    rjmp Start

ShowLED2:
    ; Диапазон 10-99: зажигаем PE2
    ldi  temp, 0b11111011       ; PE2 = 0, остальные = 1
    out  PORTE, temp
    rjmp Start

ShowLED3:
    ; Диапазон 100-999: зажигаем PE3
    ldi  temp, 0b11110111       ; PE3 = 0, остальные = 1
    out  PORTE, temp
    rjmp Start