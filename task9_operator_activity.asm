; ***************************************************************************
; Name file  : task9_operator_activity.asm
; Author     : Вохминова Д.О. М3О-122СВ-26
; Last edit  : 10.12.2026
; About      : Вариант 9 Программа проверки активности оператора
; ***************************************************************************
.nolist
.include "m128def.inc"
.list

.def temp           = r16       ; Временный регистр
.def Counter        = r17       ; Счетчик тиков до переключения индикатора
.def Debounce       = r18       ; Счетчик антидребезга
.def SaveSREG       = r19       ; Сохранение SREG
.def ExtraTime      = r20       ; Счетчик доп. задержки 15 с
.def PrevButton     = r21       ; Флаг нажатия
.def LedDiv         = r22       ; Делитель 10 мс -> 100 мс для LED
.def LedTimer       = r23       ; Таймер горения LED (5 с)
.def HalfTicks      = r24       ; Количество полуинтервалов горения индикатора
.def FreqIdx        = r25        ; Индекс частоты (0-4)
.def LedScr         = r26       ; Регистр для инверсии 

.equ F_CPU = 8000000            ; Тактовая частота 8 МГц
.equ TIMER0_PRESCALER = 1024    ; Предделитель таймера 0
.equ TIMER0_PERIOD_MS = 10      ; Период прерывания 10 мс

; Расчёт начального значения таймера для переполнения
.equ TIMER0_TICKS = (F_CPU / 1000) * TIMER0_PERIOD_MS / TIMER0_PRESCALER
.equ TIMER0_INIT = 256 - TIMER0_TICKS

.equ DEBOUNCE_TICKS   = 3         ; Антидребезг: 3 тика = 30 мс

; Константы времени горения индикатора
.equ LED_5SEC_TICKS   = 50        ; 5 с 
.equ LED_15SEC_TICKS  = 150       ; 15 с
.equ LED_TICK_DIV     = 10        ; 100 мс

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

; Подпрограмма выбора частоты (загрузка полуловины периода горения)
LoadHalfTicks:
    cpi  FreqIdx, 0
    brne LHT_1
    ldi  HalfTicks, 200        ; 0.25 Гц -> 2 с полупериод
    ret
LHT_1:
    cpi  FreqIdx, 1
    brne LHT_2
    ldi  HalfTicks, 100        ; 0.5 Гц  -> 1 с
    ret
LHT_2:
    cpi  FreqIdx, 2
    brne LHT_3
    ldi  HalfTicks, 50         ; 1 Гц    -> 0.5 с
    ret
LHT_3:
    cpi  FreqIdx, 3
    brne LHT_4
    ldi  HalfTicks, 25         ; 2 Гц    -> 0.25 с
    ret
LHT_4:
    ldi  HalfTicks, 12         ; 4 Гц    -> ~0.12 с
    ret

; Обработчик прерывания Timer0 (каждые 10 мс)
Timer0Int:
    push temp
    in   SaveSREG, SREG    ; Сохранение контекста

    ldi  temp, TIMER0_INIT ; Перезагрузка таймера
    out  TCNT0, temp

    ; Проверка кнопок
    in temp, PINB               ;
    sbrs temp, PB5              ; Если PB5 = 1 (отпущена), проверяем PB6
    rjmp BtnPressed           ; Нажата, обрабатываем нажатие
    sbrs temp, PB6              ; Если PB6 = 1 (отпущена), проверяем PB6
    rjmp BtnPressed           ; Нажата, обрабатываем нажатие

    ; Отпущена
    clr Debounce
    clr PrevButton 
    rjmp SlowTick       ; Уменьшение тика (10 мс -> 100 мс)

BtnPressed:
    ; Кнопка 1 нажата
    inc  Debounce                  ; Увеличиваем счетчик тиков
    cpi  Debounce, DEBOUNCE_TICKS  ; Прошел ли дребезг контактов?
    brlo SlowTick                  ; Нет

    tst PrevButton;
    brne SlowTick       ; Удержание кнопки, добавление 15 с
    ldi PrevButton, 1
    ldi ExtraTime, LED_15SEC_TICKS

SlowTick: 
    inc LedDiv
    cpi LedDiv, LED_TICK_DIV ; Прошло ли 100 мс?
    brne BlinkLED            ; Нет, переход к миганию

    clr LedDiv      ; Прошло - сброс

    cpi ExtraTime, 0 ; Дополнительные 15 с есть?
    breq NoExtra     ; Нет, не задерживаемся

    dec ExtraTime   ; Да, уменьшить оставшееся время
    rjmp BlinkLED   ; Переход к миганию индикатора

NoExtra:
    inc LedTimer    ; Увеличить время
    cpi LedTimer, LED_5SEC_TICKS ; Прошло ли 5 с задержки?
    brne BlinkLED   ; Нет, продолжается мигание

    ; да, 5 с истекли, переход к следующей частоте
    clr LedTimer
    inc FreqIdx ; Переход к следующей частоте

    cpi FreqIdx, 5  ; Прошли ли все частоты?
    brlo FreqNoWrap ; Еще нет, продолжаем

    clr FreqIdx ; прошли, переход к частоте 0.25 Гц после 4 Гц
FreqNoWrap:
    rcall LoadHalfTicks ; начинаем новый полупериод
    
BlinkLED:
    dec  Counter        ; Уменьшить счетчик оставшегося времени
    brne Timer0_Exit    ; Время задержки вышло - выход из прерывания

    ldi  temp, (1 << PE1)   ; Читаем состояние индикатора
    in   LedScr, PORTE
    eor  LedScr, temp           ; инвертируем только PE1
    out  PORTE, LedScr
    mov  Counter, HalfTicks     ; Считываем полупериод тиков мигания

Timer0_Exit:
    out  SREG, SaveSREG
    pop  temp
    reti

; Инициализация
Init:
    ldi  temp, HIGH(RAMEND) ; Настройка стека
    out  SPH, temp
    ldi  temp, LOW(RAMEND)
    out  SPL, temp

    ldi  temp, (1 << PE1)       ; Настройка порта PE 1
    out  DDRE, temp             ; PE1 — выход
    ser  temp                   ; Все биты = 1
    out  PORTE, temp            ; Гасим светодиод

    clr  temp                   ; Настройка кнопок
    out  DDRB, temp             ; PB5, PB6 — входы
    ldi  temp, (1 << PB5) | (1 << PB6) ; На PB5, PB6 подтяжка
    out  PORTB, temp            

    ldi  temp, (1 << CS02) | (1 << CS01) | (1 << CS00) ; Настройка предделителя
    out  TCCR0, temp            ; Таймера0 = 1024

    ldi  temp, TIMER0_INIT              ; Начальное значение таймера
    out  TCNT0, temp

    ldi  temp, (1 << TOIE0)             ; Разрешение прерываний по переполению
    out  TIMSK, temp                    ; Таймера

    ; Очистка регистров
    clr  Debounce
    clr  PrevButton
    clr  LedDiv
    clr  LedTimer
    clr  FreqIdx
    clr HalfTicks

    rcall LoadHalfTicks ; Вызов подпрограммы мигания
    mov  Counter, HalfTicks  ; Загрузка времени мигания в зависимости от текущей частоты

    sei                         ; Глобальное разрешение прерываний

Start:
    ; Красный горит 5 с, частота 0.25 Гц
    ; Красный горит 5 с, частота 0.5 Гц
    ; Красный горит 5 с, частота 1 Гц
    ; Красный горит 5 с, частота 2 Гц
    ; Красный горит 5 с, частота 4 Гц
    rjmp Start