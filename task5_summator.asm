; ***************************************************************************
; Name file  : task5_summator.asm
; Author     : Вохминова Д.О. М3О-122СВ-26
; Last edit  : 29.11.2026
; About      : Вариант 5 Программа-калькулятор двух 9-разрядных чисел
; ***************************************************************************
.nolist
.include "m128def.inc"
.list

.dseg
.org SRAM_START
PrevBtn:    .byte 1     ; Предыдущее состояние кнопок (для антидребезга)

.cseg
.def temp           = r16
.def A0             = r17     ; Регистры троек первого слагаемого
.def A1             = r18
.def A2             = r19
.def B0             = r20     ; Регистры троек второго слагаемого
.def B1             = r21
.def B2             = r22
.def Sum0           = r23     ; Регистры троек суммы
.def Sum1           = r24
.def Sum2           = r25
.def SaveSREG       = r26     ; Регистр сохранения состояния SREG
.def Debounce       = r27     ; Счетчик антидребезга
.def DisplayTimer   = r28     ; Регистр времени работы индикатора суммы
.def Flags          = r29     ; Регистр состояния флагов (F_RESET, F_BUTTON1, F_BUTTON2)
.def Triple         = r30     ; Регистр троек
.def State          = r31     ; Регистр состояния калькулятора

.equ F_RESET     = 2     ; Бит флага сброса
.equ F_BUTTON1   = 3     ; Бит флага нажатия кнопки 1
.equ F_BUTTON2   = 4     ; Бит флага нажатия кнопки 2

.equ STATE_A0   = 0      ; Работа с младшей тройкой первого слагаемого
.equ STATE_A1   = 1      ; Работа с второй тройкой первого слагаемого
.equ STATE_A2   = 2      ; Работа со старшей тройкой первого слагаемого
.equ STATE_B0   = 3      ; Работа с младшей тройкой второго слагаемого
.equ STATE_B1   = 4      ; Работа с второй тройкой второго слагаемого
.equ STATE_B2   = 5      ; Работа со старшей тройкой второго слагаемого
.equ STATE_SUM0 = 6      ; Работа с младшей тройкой суммы
.equ STATE_SUM1 = 7      ; Работа с второй тройкой суммы
.equ STATE_SUM2 = 8      ; Работа со старшей тройкой суммы

.equ F_CPU = 8000000                ; Тактовая частота 8 МГц
.equ TIMER0_PRESCALER = 1024        ; Предделитель 1024
.equ TIMER0_PERIOD_MS = 10          ; Период тика 10 мс
.equ TIMER0_TICKS = (F_CPU / 1000) * TIMER0_PERIOD_MS / TIMER0_PRESCALER
.equ TIMER0_INIT = 256 - TIMER0_TICKS
.equ DEBOUNCE_TICKS = 3             ; Количество тиков антидребезга (30 мс)
.equ DISPLAY_TIME = 200             ; Время вывода троек на индикаторах (2 с)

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

; Обработчик прерывания Timer0 (каждые 10 мс)
Timer0Int:
    push temp
    push r0                     ; Сохранение PrevButton
    in   SaveSREG, SREG
    
    ldi  temp, TIMER0_INIT      ; Перезапуск таймера
    out  TCNT0, temp
    
    inc DisplayTimer ; При срабатывании прерывания таймер показа суммы увеличивается

    ; Читаем кнопки
    in   temp, PINB
    andi temp, (1<<PB5) | (1<<PB6)
    
    cpi  temp, 0 ; Нажаты ли обе кнопки?
    brne CheckDebounce ; Нет, проверяем антидребезг
    
    ; Обе нажаты — выставляем флаг сброса
    sbr  Flags, (1<<F_RESET)
    clr  Debounce
    rjmp Timer0_Exit

CheckDebounce:
    ; Сравниваем текущее состояние с предыдущим
    lds  r0, PrevBtn            ; Читаем PrevBtn
    
    cp   temp, r0               ; Сравниваем с предыдущим
    breq StableState            ; Состояние не изменилось
    
    ; Состояние изменилось — это может быть дребезг
    sts  PrevBtn, temp          ; Сохраняем новое состояние
    clr  Debounce               ; Сбрасываем счётчик
    rjmp Timer0_Exit            ; Выход из прерывания

StableState:
    ; Если состояние стабильно
    cpi  Debounce, DEBOUNCE_TICKS ; В течение 30 мс
    brsh Timer0_Exit            ; Если уже было нажатие, ожидание смены состояния
    inc  Debounce               ; Инкремент счетчика антидребезга
    cpi  Debounce, DEBOUNCE_TICKS ; Ужк прошло 30 мс?
    brne Timer0_Exit            ; Нет, выход из прерывания
    
    ; Да, можно обработать нажатие
    lds  temp, PrevBtn          ; Загружаем стабильное состояние
    
    ; Проверяем кнопку 1
    sbrs temp, PB5              ; Если PB5 = 1 (не нажата), пропускаем
    rjmp Btn1_Pressed           ; Если кнопка 1 нажата
    
    rjmp CheckBtn2 ; Иначе, проверяем кнопку 2

Btn1_Pressed:
    sbrc Flags, F_BUTTON1       ; Если F_BUTTON1 = 0, пропускаем
    rjmp CheckBtn2              ; Флаг уже установлен — не обрабатываем
    sbr  Flags, (1<<F_BUTTON1)  ; Устанавливаем флаг
    rjmp CheckBtn2              ; Проверяем кнопку 2

CheckBtn2:
    ; Проверяем кнопку 2
    sbrs temp, PB6              ; Если PB6 = 1 (не нажата), пропускаем
    rjmp Btn2_Pressed           ; Кнопка 2 нажата
    
    rjmp Timer0_Exit            ; Выход из прерываний

Btn2_Pressed:
    sbrc Flags, F_BUTTON2       ; Если F_BUTTON2 = 0, пропускаем
    rjmp Timer0_Exit            ; Флаг уже установлен, выходим из прерывания
    sbr  Flags, (1<<F_BUTTON2)  ; Если не установлен, устанавливаем флаг

Timer0_Exit:
    out  SREG, SaveSREG
    pop  r0
    pop  temp
    reti

; Подпрограмма увеличения тройки
IncrementTriple:
    cpi State, STATE_A0         ; Состояние записи младшей тройки первого слагаемого?
    breq IncA0
    cpi State, STATE_A1
    breq IncA1
    cpi State, STATE_A2
    breq IncA2
    cpi State, STATE_B0
    breq IncB0
    cpi State, STATE_B1
    breq IncB1
    cpi State, STATE_B2
    breq IncB2
    ret

IncA0:
    inc A0
    andi A0, 0b00000111         ; Оставляем только 3 младших бита
    ret

IncA1:
    inc A1
    andi A1, 0b00000111
    ret

IncA2:
    inc A2
    andi A2, 0b00000111
    ret

IncB0:
    inc B0
    andi B0, 0b00000111
    ret

IncB1:
    inc B1
    andi B1, 0b00000111
    ret

IncB2:
    inc B2
    andi B2, 0b00000111
    ret

; Подпрограмма выбора тройки для вывода на индикаторы
DisplayTriple:
    cpi State, STATE_A0         ; Работаем с младшей тройкой первого слагаемого?
    breq DisplayA0              ; Вывод на индикаторы
    cpi State, STATE_A1
    breq DisplayA1
    cpi State, STATE_A2
    breq DisplayA2
    cpi State, STATE_B0
    breq DisplayB0
    cpi State, STATE_B1
    breq DisplayB1
    cpi State, STATE_B2
    breq DisplayB2
    cpi State, STATE_SUM0
    breq DisplaySum0
    cpi State, STATE_SUM1
    breq DisplaySum1
    cpi State, STATE_SUM2
    breq DisplaySum2
    ret

; Загрузка троек в регистр перед выводом на индикаторы
DisplayA0:
    mov Triple, A0              ; Загрузка состояния регистра тройки
    rjmp DisplayLEDs

DisplayA1:
    mov Triple, A1
    rjmp DisplayLEDs

DisplayA2:
    mov Triple, A2
    rjmp DisplayLEDs

DisplayB0:
    mov Triple, B0
    rjmp DisplayLEDs

DisplayB1:
    mov Triple, B1
    rjmp DisplayLEDs

DisplayB2:
    mov Triple, B2
    rjmp DisplayLEDs

DisplaySum0:
    mov Triple, Sum0
    andi Triple, 0b00000111     ; Младшие 3 бита
    rjmp DisplayLEDs

DisplaySum1:
    mov Triple, Sum1
    andi Triple, 0b00000111     ; Средние 3 бита
    rjmp DisplayLEDs

DisplaySum2:
    mov Triple, Sum2
    andi Triple, 0b00000111     ; Старшие 3 бита
    rjmp DisplayLEDs

; Подпрограмма вывода на индикаторы
DisplayLEDs:
    ser temp                    ; лог 1 
    sbrc Triple, 0              ; Бит 0 установлен?
    cbr temp, (1 << PE1)        ; Да, СИД 1 горит

    sbrc Triple, 1              ; Бит 1 установлен?
    cbr temp, (1 << PE2)        ; Да, СИД 2 горит

    sbrc Triple, 2              ; Бит 2 установлен?
    cbr temp, (1 << PE3)        ; Да, СИД 3 горит
    
    out  PORTE, temp
    ret

; Подпрограмма перехода к следующему состоянию
NextState:
    inc State                   ; Переход к следующему состоянию
    cpi State, STATE_SUM0       ; Пока НЕ перешли к состоянию суммирования
    brlo NoCalculate            ; Не готовы считать сумму

    ; Иначе можно суммировать
    rcall CalculateSum          ; Считаем сумму
    clr  DisplayTimer           ; Сбрасываем таймер дисплея
    ret

NoCalculate:
    ret

; Подпрограмма рассчета суммы
CalculateSum:
    mov  temp, A0
    add  temp, B0               ; temp = A0 + B0
    
    mov  Sum0, temp
    andi Sum0, 0b00000111       ; Оставляем только 3 младших бита
    
    lsr  temp                   ; Сдвиг битов для переноса в следующую тройку
    lsr  temp                   ;
    lsr  temp                   ; 

    add  temp, A1               ; Следующая тройка
    add  temp, B1               ;
    
    mov  Sum1, temp
    andi Sum1, 0b00000111       ; Маскируем 3 бита
    
    lsr  temp                   ; Сдвиг битов для переноса в следующую тройку
    lsr  temp
    lsr  temp

    add  temp, A2
    add  temp, B2               ;
    
    mov  Sum2, temp
    andi Sum2, 0b00000111       ; Маскируем 3 бита
    ret

; Инициализация
Init:
    ldi  temp, HIGH(RAMEND)             ; Инициализация указателя стека
    out  SPH, temp
    ldi  temp, LOW(RAMEND)
    out  SPL, temp

    ldi  temp, (1 << PE1) | (1 << PE2) | (1 << PE3) ; Порты PE1-3 на выход
    out  DDRE, temp
    ser  temp                           ; лог 1
    out  PORTE, temp                    ; СИД выключены

    clr  temp                           ; Лог 0
    out  DDRB, temp                     ; Порты PB5-6 на вход
    ldi  temp, (1 << PB5) | (1 << PB6)  ; Подтяжка на кнопках PB5 PB6
    out  PORTB, temp

    ldi  temp, (1 << CS02) | (1 << CS01) | (1 << CS00) ; Предделитель таймера 1024
    out  TCCR0, temp
    ldi  temp, TIMER0_INIT              ; Инициализация таймера начальным значением
    out  TCNT0, temp
    ldi  temp, (1 << TOIE0)             ; Установка бита разрешения переполнения таймера
    out  TIMSK, temp

    ; Обнуление регистров
    clr  State          ; Состояние калькулятора
    clr  A0             ; Младшая тройка первого слагаемого
    clr  A1             ; Средняя тройка первого слагаемого
    clr  A2             ; Старшая тройка первого слагаемого
    clr  B0             ; Младшая тройка второго слагаемого
    clr  B1             ; Средняя тройка второго слагаемого
    clr  B2             ; Старшая тройка второго слагаемого
    clr  Sum0           ; Младшая тройка суммы
    clr  Sum1           ; Средняя тройка суммы
    clr  Sum2           ; Старшая тройка суммы
    clr  Flags          ; Флаги
    clr  Debounce       ; Обнуление счетчика антидребезга
    clr  DisplayTimer   ; Очистка таймера индикаторов

    ; Инициализация переменных в SRAM
    ser temp                            ; лог 1
    sts  PrevBtn, temp                  ; Сохраняем в SRAM (кнопки не нажаты)

    sei                                 ; Глобальное разрешение прерываний

Start:
    ; Нужен ли сброс (при нажатии обеих кнопок)
    sbrs Flags, F_RESET                 ; 
    rjmp Button1                        ; Сброс не нужен
    
    ; Сброс нужен, очищаем регистры
    clr  A0             ; Младшая тройка первого слагаемого
    clr  A1             ; Средняя тройка первого слагаемого
    clr  A2             ; Старшая тройка первого слагаемого
    clr  B0             ; Младшая тройка второго слагаемого
    clr  B1             ; Средняя тройка второго слагаемого
    clr  B2             ; Старшая тройка второго слагаемого
    clr  Sum0           ; Младшая тройка суммы
    clr  Sum1           ; Средняя тройка суммы
    clr  Sum2           ; Старшая тройка суммы
    clr  Flags          ; Флаги
    clr  Debounce       ; Обнуление счетчика антидребезга
    clr  DisplayTimer   ; Очистка таймера индикаторов
    clr  State          ; Возврат в начальное состояние

    rjmp UpdateLEDs     ; Обновляем индикаторы

Button1:
    sbrs Flags, F_BUTTON1               ; Проверка кнопки 1
    rjmp Button2                        ;  Если не нажата, то переходим к кнопке 2
    
    ; Кнопка 1 нажата — обрабатываем
    cbr  Flags, (1 << F_BUTTON1)        ; Сбрасываем флаг
    rcall IncrementTriple               ; Делаем инкремент нужной тройки
    rjmp UpdateLEDs                     ; Вывод на индикаторы результат

Button2:
    sbrs Flags, F_BUTTON2               ; Проверка кнопки 2
    rjmp CheckDisplayMode               ; Нажата, переходим к проверке состояния
    
    ; Кнопка 2 нажата — обрабатываем
    cbr  Flags, (1 << F_BUTTON2)        ; Сбрасываем флаг
    cpi  State, STATE_SUM0              ; Если выводим сумму, кнопка 2 игнорируется
    brsh CheckDisplayMode               ; Если состояние >= 6 (режим просмотра суммы)
    rcall NextState                     ; Переход к следующему состоянию
    rjmp UpdateLEDs                     ; Обновляем индикаторы

CheckDisplayMode:
    cpi  State, STATE_SUM0              ; Если не дошли до суммирования
    brlo UpdateLEDs                     ; Выводим результат на индикаторы

    ; Иначе, выводим результат суммирования в течение 2 с
    cpi  DisplayTimer, DISPLAY_TIME     ; Прошло ли 2 с?
    brlo UpdateLEDs                     ; Нет, выводим результат

    ; 2 с прошли, переключаем состояние
    clr  DisplayTimer
    inc  State                          ; Переходим в следующее состояние
    cpi  State, STATE_SUM2 + 1          ; Закончили ли выводить сумму?
    brne NotLoop
    ldi  State, STATE_SUM0              ; Да, снова вывести младшие разряды суммы

NotLoop:

UpdateLEDs:
    rcall DisplayTriple                 ; Вызов подпрограммы вывода на индикаторы необходимой тройки
    rjmp Start                          ; Возврат к началу цикла