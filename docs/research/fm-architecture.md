# bloom FM — архитектура ядра файлового менеджера

Статус: research / проектная записка. Дата: 2026-12-31.
Платформа: Linux, Blood 0.0.23+ (`pkg/tui`, `pkg/ui`), без внешних зависимостей кроме libc.
Область: ядро (модель, листинг, операции, корзина, undo, архивы, превью, поиск, переименование, дубликаты, ввод, темы) и способ его проверять без экрана.

---

## 0. Резюме и принципы

1. **Ядро не знает про экран.** `bloom.core` — чистая библиотека состояний и действий: принимает `KeyEvent`/`AppEvent`, возвращает новое состояние и список `Effect` (что сделать). Рендер и ввод — отдельные пакеты. Это даёт headless-тесты и два фронтенда (`pkg/tui` — P0, `pkg/ui` — P2) без переписывания логики.
2. **UI-поток никогда не делает I/O.** Ни одного `stat`, `readdir`, `open` в колбэке отрисовки/ввода. В Blood это можно зафиксировать на уровне манифеста: у пакета `bloom.core` и `bloom.tui` стоит `caps: []` (или без `.Fs`), поэтому обращение к `std.sys.Fs` из них просто не соберётся. Файловые операции живут в `bloom.fs`, `bloom.trash`, `bloom.journal`, `bloom.archive`.
3. **Листинг — поток, а не функция.** Каталог отдаётся чанками: имена из `readdir` приходят сразу, `stat` подтягивается только для видимой страницы (± overscan), сортировка и фоновые обходы идут в воркерах. Это прямой ответ на проблему ranger (синхронный `stat` всех записей, зависание на медленном FUSE) и на приём yazi (chunked loading, preload, discardable-задачи, приоритеты).
4. **Ничего не теряется.** Любая мутирующая операция пишет намерение в журнал до действия, а удаление по умолчанию идёт в freedesktop-корзину. Undo — это инверсия записи журнала, а не «второе удаление».
5. **Все внешние строки — недоверенные.** Имена файлов, содержимое превью, имена в архивах: санитизация перед выводом (`terminal.sanitize`, `v.text_untrusted`), запрет `..`/абсолютных путей при распаковке, `O_NOFOLLOW` и `*at`-вызовы от dirfd.
6. **Приоритеты.** P0 — то, без чего это не файловый менеджер; P1 — «флагманские» функции; P2 — расширения. Полная таблица в §14.

Поток данных:

```
            KeyEvent / Tick
                  │
        ┌─────────▼──────────┐   Effect (Job)   ┌────────────────────────┐
        │  bloom.core        │ ───────────────► │ воркеры (fork-задачи)  │
        │  state + reducer   │                  │ list / stat / preview  │
        │  caps: []          │ ◄─────────────── │ op / search / hash     │
        └─────────┬──────────┘   AppEvent       └───────────┬────────────┘
                  │                                         │
        ┌─────────▼──────────┐                  ┌───────────▼────────────┐
        │ bloom.tui (draw)   │                  │ bloom.fs (std.os/Fs)   │
        │ только чтение state│                  │ Local / Archive / Trash│
        └────────────────────┘                  └────────────────────────┘
```

---

## 1. Модель данных

### 1.1 Имя файла — байты, не `str`

В Linux имя — произвольная последовательность байт кроме `/` и `\0`. `str` в Blood — UTF-8, поэтому хранить имя как `str` нельзя: файл с именем в latin-1/CP1251 либо уронит валидацию, либо будет молча искажён, а операции (`rename`, `unlink`, `openat`) должны получать исходные байты. В `std.os` уже есть байтовые варианты: `open_dir_bytes`, `unlink_at_bytes`, `rename_at_bytes`, `rename_bytes`, `lstat_bytes`, `stat_bytes`.

```blood
@derive(Eq, Hash)
pub struct Name {
    bytes: Bytes,        // сырые байты, без NUL и '/'
    lossy: bool,         // true, если bytes не являются валидным UTF-8
}
// Name.display() -> str   (замена невалидных последовательностей на U+FFFD, только для UI)
// Name.as_bytes() -> [u8] (для syscalls и для ключей кэша)
```

Правило: **все операции и ключи кэша — по `bytes`; `display()` — только для отрисовки.** Поиск и сортировка по имени работают по заранее посчитанному «свёрнутому» ключу (case-fold + нормализация), который тоже байтовый.

### 1.2 `FileEntry`

```blood
@derive(Copy, Eq)
pub enum EntryKind { File, Dir, Symlink, Fifo, Socket, CharDev, BlockDev, Unknown }

@derive(Copy, Eq)
pub enum StatState { Pending, Done, Failed, Skipped }   // Skipped: не stat'или (вне видимой страницы)

@derive(Copy, Eq)
pub struct EntryFlags {
    hidden: bool = false,
    exec: bool = false,
    readonly: bool = false,
    broken_link: bool = false,
    setuid: bool = false,
    setgid: bool = false,
    sticky: bool = false,
    sparse: bool = false,
}

pub struct FileEntry {
    name: Name,             // 24 Б + арена
    size: u64,              // st_size; у каталога 0, пока не посчитан (лениво, §2.6)
    mtime: i64,             // ns от epoch; 0 = ещё не знаем
    ctime: i64,
    kind: EntryKind,        // из d_type, если файловая система его отдаёт
    mode: u16,              // st_mode & 0o7777; 0 = неизвестно
    inode: u64,             // st_ino
    inode_hi: u64,          // старшие 64 бита (см. std.sys.Stat.inode_hi)
    dev: u64,               // st_dev
    nlink: u32,
    flags: EntryFlags,
    stat: StatState,
}
```

Важные решения:

* **`path` в записи не хранится.** Путь = `listing.dir` + `name`, доступен как `listing.path_of(i)`. Дублировать строку на 100 000 записей — это ~5–10 МБ мусора и лишние аллокации; для плоских представлений (результаты поиска, дубликаты) есть отдельный `FoundEntry { path: VPath, entry: FileEntry }`.
* **`stat` не обязателен для существования записи.** `readdir` даёт `d_name` и `d_type` (`std.os.DirFd.list_dir` → `std.sys.DirEntry { name, kind, hidden }`), но не размер и не mtime. Поэтому запись создаётся со `StatState.Pending` и нулями, а `stat` заполняет её позже. `std.sys.Stat` уже содержит всё нужное: `kind, len, modified, inode, inode_hi, mode, dev, changed, nlink`.
* **`hidden`** — из `DirEntry.hidden` (на POSIX всегда `false`), поэтому «скрытость» на Linux считаем сами: имя начинается с `.`.
* **Права** — `mode` (`st_mode & 0o7777`); для отображения `rwxr-xr-x` и для `exec`-подсветки. `setuid/setgid/sticky` — в `EntryFlags`, они важны для предупреждений при копировании.
* **Сравнение файлов** — только `(dev, inode, inode_hi)` (или `std.sys.Stat.file_id`), не «низкий inode».
* Размер структуры ~96 байт. 100 000 записей ≈ 9,6 МБ + арена имён 2–3 МБ + `order: Vec<u32>` 0,4 МБ. Это приемлемо, но кэш листингов всё равно ограничиваем (см. §2.5).

### 1.3 `DirListing`

```blood
@derive(Copy, Eq)
pub enum ListingState { Scanning, Complete, Failed, Stale }  // Stale = показано из кэша, идёт перепроверка

pub struct DirListing {
    dir: VPath,
    id: DirId,               // (dev, inode, inode_hi) каталога
    gen: u64,                // поколение: чанки/статы с другим gen отбрасываются
    names: Vec<FileEntry>,   // в порядке чтения (физическом)
    order: Vec<u32>,         // порядок отображения (сортировка+фильтр) -> индексы в names
    by_name: NameIndex,      // hash-таблица name -> index (для O(1) поиска и выделения)
    state: ListingState,
    total: u64,              // сколько имён уже прочитано
    stat_done: u64,          // сколько записей имеют StatState.Done
    error: Option<FsError>,
    sig: DirSignature,       // dev, inode, mtime_ns, size каталога — для валидации кэша
    loaded_ns: u64,
    sort: SortKey,           // Name | Size | Mtime | Kind | Ext; + reverse
    filter: FilterState,
}
```

* `names` — единственный владелец записей; `order` — перестановка индексов. Сортировка/фильтрация не двигают 96-байтные структуры, а переставляют `u32` — на 100k это единицы миллисекунд.
* `gen` — монотонный номер поколения панели. Любой чанк/батч статов, пришедший с `gen != pane.gen`, отбрасывается в UI за O(1) (см. §2.4).
* `sig` снимается один раз при открытии (`lstat` каталога) и позволяет проверить кэш при повторном заходе: если `(dev, ino, mtime, size)` совпали — показываем кэш сразу, но всё равно запускаем фоновую перепроверку (stale-while-revalidate).

### 1.4 `VirtualPath`

```blood
@derive(Copy, Eq, Hash)
pub enum Scheme { Local, Archive, Remote }

pub struct VPath {
    scheme: Scheme,
    base: str,      // Local: "/home/u/proj"; Archive: "/home/u/a.zip"; Remote: "smb://host/share"
    inner: str,     // Local: ""; Archive: "src/main.rs" (без ведущего '/'); Remote: путь внутри
    provider: u32,  // индекс в ProviderRegistry (только для Remote)
}
```

Каноническая строка (для логов, буфера обмена, конфига, ключей кэша):

| Схема | Пример |
|---|---|
| Local | `local:/home/u/proj/src` |
| Archive | `archive:/home/u/dist/app.zip!/src/main.rs` |
| Вложенный архив | `archive:/home/u/a.zip!/b.tar!/x/y` (глубина ≤ 3) |
| Remote | `remote:1:smb://host/share/dir` |

Инварианты (проверяются property-тестами): `parse(format(p)) == p`; `parent()` идемпотентно поднимает до корня схемы; `child()` запрещает `/`, `\0`, `.` и `..`; `inner` у Archive всегда относительный и нормализованный. Корни: `local:/`, `archive:<файл>!` (корень архива), `remote:<id>:`.

### 1.5 Абстракция FS-провайдера

Провайдеры известны на этапе компиляции (Local, Archive, Trash, Remote), поэтому вместо trait-объектов — **тегированный enum + общие функции**; это даёт исчерпывающий `match` и нулевую цену диспетчеризации. Обобщённый код (`P: Backend`) — по желанию, для тестов.

```blood
@derive(Copy, Eq)
pub struct BackendCaps {
    read: bool, write: bool, trash: bool, rename: bool, chmod: bool,
    xattr: bool, hardlink: bool, symlink: bool, watch: bool,
    seekable: bool, case_sensitive: bool,
}

pub enum Backend { Local(LocalFs), Archive(ArchiveFs), Trash(TrashFs), Remote(RemoteFs) }

pub fn list_chunk(b: Backend, dir: &VPath, cur: &mut Cursor, max: u32) -> Result<ListChunk, FsError>
pub fn stat(b: Backend, p: &VPath) -> Result<FileStat, FsError>
pub fn stat_batch(b: Backend, dir: &VPath, names: &[Name]) -> Result<Vec<FileStat>, FsError>
pub fn open_read(b: Backend, p: &VPath) -> Result<FileHandle, FsError>
pub fn create(b: Backend, p: &VPath, how: OpenHow) -> Result<FileHandle, FsError>
pub fn mkdir(b: Backend, p: &VPath) -> Result<(), FsError>
pub fn rename(b: Backend, from: &VPath, to: &VPath, flags: RenameFlags) -> Result<(), FsError>
pub fn remove(b: Backend, p: &VPath, recursive: bool) -> Result<(), FsError>
pub fn read_link(b: Backend, p: &VPath) -> Result<Name, FsError>
pub fn watch(b: Backend, dir: &VPath, sink: WatchSink) -> Result<WatchHandle, FsError>   // P1
```

```blood
pub enum FsError {
    NotFound, PermissionDenied, AlreadyExists, NotADirectory, IsADirectory,
    NotEmpty, CrossDevice, ReadOnlyFs, NoSpace, NameTooLong, IsSymlink,
    Unsupported { what: str }, Cancelled, Stale, Io { code: i32 },
}
```

Правила:
* Local реализует всё через `std.os` (`DirFd`, `*at`-вызовы, `statx`, `copy_file_range_all`, `symlinkat`, `readlinkat`) и `std.sys.Fs` для простых путей; xattr и inotify — через libc FFI (в `std.os` их нет, см. §15).
* Archive — read-only на P0; `write` появляется на P2 через перепаковку (см. §5).
* Trash — read-only представление корзины (несколько корзин, §4).
* `BackendCaps` проверяются до планирования операции: «переименовать внутри zip» → понятная ошибка, а не `Unsupported` из глубины.

---

## 2. Асинхронность и потоки

### 2.1 Что даёт Blood

Из `blood guide concurrency` (0.0.23): `scope { … }` (join на выходе), `scope(max_concurrency = N)`, `fork { expr } -> Task<T,E>`, `Task.join/cancel`, `all { }`, `race { }`, `with_timeout(d) { }`, `CancelSource`/`CancelToken` (отменяют `sleep`, `Channel.recv/send`, `wait_any`), `std.sync.Channel<T>` (линейный MPMC, `try_send/try_recv/send/recv`, `sink().share()`), `std.sync.Atomic<T>`, `Mutex<T>`, `Shared<T>`, `WaitFlag`, `std.tasks.par_map/par_for_chunks_mut`, `PoolTasks`.

Два ограничения, которые определяют архитектуру:

1. **Воркеры `PoolTasks` (`par_map`) не имеют доступа к `std.os` и большинству `std.sys`-сервисов** — только `Mutex`/`Atomic`/каналы. Значит: файловый I/O — только в собственных `fork`-задачах (у каждой свой доступ к `std.sys.Fs`/`std.os`), а `par_map` — для чистого CPU (хеширование буферов, подсветка, сопоставление с regex).
2. **Отмена кооперативная.** `CancelToken` не прерывает `read(2)` на зависшем NFS/FUSE. Поэтому отменяемость обеспечивается *размером шага*: чанк `readdir`, кусок файла 8 МиБ, строка превью, элемент списка. Проверка токена/поколения — между шагами.

### 2.2 Топология потоков

| Пул | Потоков | Задачи | Приоритет |
|---|---|---|---|
| UI | 1 (главный) | `tui.run`: ввод, reducer, draw | — |
| `list` | 2 | `readdir` чанками + первичная сортировка | High (видимая панель), Normal (соседняя) |
| `stat` | 4 | `statx` для видимой страницы ± overscan | High |
| `preview` | 2 | определение типа, текст, картинки, листинг архива | Normal (текущая панель), Low (preload) |
| `op` | 1 планировщик + 2–4 копировщика | план, конфликты, копирование, корзина | Normal |
| `search` | 1 координатор + `Tasks.width()` для CPU-этапа | обход, grep, fuzzy-скоринг | Normal |
| `hash` | `Tasks.width()` (`par_map_dynamic`) | xxh64/BLAKE3 по буферам | Low |

Обмен — только через `Channel<AppEvent>` (ёмкость 1024, `try_send` из UI, `recv` в воркерах) и `Channel<Job>` на пул (ёмкость 64). UI забирает события в начале каждого тика, не более ~256 сообщений или 4 мс, чтобы не залипнуть на шторме.

```blood
// эскиз; точные сигнатуры tui.run сверить с pkg/tui/INTERFACE.md
pub fn main() -> u8 {
    provide { std.sys.Host, std.tasks.PoolTasks } {
        let (tx, rx) = Channel.new<AppEvent>(1024)
        let sink = tx.sink().share()
        let cancel = CancelSource.new()
        scope {
            fork { list_worker(sink.share(), cancel.token()) }
            fork { stat_worker(sink.share(), cancel.token()) }
            fork { preview_worker(sink.share(), cancel.token()) }
            fork { op_worker(sink.share(), cancel.token()) }
            tui.run(mut rt, mut state, cfg, wch, rx, draw, on, on_event)
        }
    }
}
```

Линеарность: `Sink` линеен — каждый воркер получает `sink.share()` и обязан отпустить его на выходе (`Sink.release`), иначе `rx` не закроется и `scope` не завершится. `Channel` — тоже линейный: `tx.sink()` отдаёт sink, `tx` можно отпустить.

### 2.3 Событийная модель

```blood
pub enum AppEvent {
    ListingChunk  { pane: PaneId, gen: u64, from: u32, entries: Vec<FileEntry> },
    ListingDone   { pane: PaneId, gen: u64, total: u64 },
    ListingFailed { pane: PaneId, gen: u64, err: FsError },
    StatsBatch    { pane: PaneId, gen: u64, stats: Vec<StatUpdate> },   // from + len + stat
    OpProgress    { op: OpId, done: u64, total: u64, files: u64, eta_ms: Option<u64> },
    OpConflict    { op: OpId, conflicts: Vec<Conflict> },
    OpFinished    { op: OpId, outcome: Outcome },
    PreviewReady  { pane: PaneId, gen: u64, preview: Preview },
    PreviewFailed { pane: PaneId, gen: u64, err: FsError },
    SearchBatch   { search: SearchId, hits: Vec<Hit>, scanned: u64 },
    SearchDone    { search: SearchId, outcome: SearchOutcome },
    WatchEvent    { dir: VPath, kind: WatchKind },                      // P1
    FsNotice      { text: str, level: NoticeLevel },                    // «каталог удалён», «нет прав»
}
```

Reducer — чистая функция `(state, event) -> state + Vec<Effect>`; `Effect` — это `Job` для воркера. В тестах вместо воркеров подставляется `FakeFs` и события подаются вручную — так проверяется и порядок, и отмена, и гонки «чанк пришёл после смены каталога».

### 2.4 Отмена устаревших листингов

Три уровня, все O(1):

1. **Поколение панели.** `pane.gen: u64` в состоянии; при навигации `gen += 1`. Воркер получает `gen` в задаче и после каждого чанка сравнивает с `Shared<Atomic<u64>>`-счётчиком панели: не совпало — выходит, ничего не отправляя. В UI дополнительная проверка `ev.gen == pane.gen` — на случай, если событие уже лежало в канале.
2. **`CancelToken`.** У задачи есть токен от `CancelSource`; навигация/выход/смена вкладки вызывают `cancel`. Токен будит `Channel.recv`/`sleep`, но не `read(2)` — поэтому п.1 всё равно нужен.
3. **Тикет для CPU-этапов.** Для превью и подсветки, где отмена проверяется внутри цикла: `Atomic<u64>` с текущим `preview_gen`; цикл раз в N строк/чанков читает его и сравнивает со своим. Это ровно приём yazi («discardable tasks»).

Правило: **устаревший результат никогда не попадает в состояние**, но и не блокирует: UI не делает `join`, `Task.cancel` вызывается только при закрытии scope.

### 2.5 Кэш листингов и инвалидация

* `DirCache` на `pkg/cache` (`Cache<DirKey, SharedDirListing>`; LRU/TinyLFU + TTL). Ключ — канонический `VPath`; вес — число записей. Бюджет по умолчанию: 200 000 записей или 64 МБ, что раньше.
* **Stale-while-revalidate.** При заходе в каталог: если `sig` кэша совпадает с текущим `lstat` каталога — публикуем кэш мгновенно (`ListingState.Stale`) и параллельно запускаем фоновое чтение; если не совпал — показываем кэш как «устаревший» (серым) и заменяем по мере прихода чанков.
* **События ФС (P1).** `inotify` через libc (`inotify_init1`, `inotify_add_watch`) или `pkg/watch`: watch ставится только на видимые и соседние каталоги (не рекурсивно — inotify не рекурсивен, и рекурсивные watch на дереве — это отдельная проблема масштаба). `IN_Q_OVERFLOW` → сбросить кэш каталога и перечитать. Для сетевых ФС — fallback-поллинг `mtime` раз в 2 с.
* **Свои операции.** После завершения `op` ядро само инвалидирует затронутые каталоги (по списку `dirs_touched` в плане) и, если каталог открыт, инициирует перечитывание — не полагаясь на inotify (свои же события можно не отличить от чужих, см. inotify(7)).
* **Preload соседей.** После того как панель «устоялась» (нет ввода 150 мс), в `list`-пул уходит задача Normal-приоритета на родительский каталог и на подсвеченный каталог — как в yazi. Это то, что делает навигацию мгновенной.

### 2.6 Чанковый листинг и ленивый `stat`

Алгоритм открытия каталога:

1. UI: `gen += 1`, сброс `DirListing`, публикация кэша (если есть), `try_send(ListJob { pane, gen, path })`.
2. Воркер: `DirFd.open_dir(path)` (или `open_dir_nofollow` для путей из пользовательского ввода); `DirCursor.read_chunk(dir, buf, 256 KiB)` — в Blood уже есть `DirCursor` с `chunk_cap`, `next`, `chunk_bytes`, `chunk_has_name`, так что чанковое чтение не требует своих getdents-обёрток. Парсим `RawDirent` в имена, шлём `ListingChunk` каждые 1024 записи или 8 мс.
3. UI: дописывает `names`, вставляет в `by_name`, помечает грязным видимый срез; сортировка — только видимой страницы (и, если сортировка по имени, `order` можно досортировать при `ListingDone`).
4. **`stat` — по видимой странице.** После первого чанка UI заказывает `StatJob` для `rows` ± `rows` (overscan) — это 50–100 записей. При прокрутке — для новой страницы. Полный `stat` всех 100k запускается только если (а) включена сортировка по размеру/mtime, (б) включён столбец размера для всего каталога, (в) идёт поиск дубликатов. До прихода статов размер показывается как «—», а не как «0».
5. `StatJob` использует `statx` с `AT_STATX_DONT_SYNC` (в `std.os` есть `BorrowedDirFd.statx_in` и константа) — на сетевых ФС это не даёт ядру синхронизировать атрибуты с сервером. На медленном FUSE это единственный способ не подвесить пул.
6. Сортировка по имени: ключ (case-fold + natural compare) считается один раз при вставке и кладётся в арену; `order.sort_unstable_by` по ключу. 100k — 10–20 мс, уходит в `list`-воркер, не в UI.

Почему не «поток на каталог»: в одном каталоге 100k файлов — это один поток, а бутылочное горлышко — `stat`, а не число каталогов. Для рекурсивных обходов (поиск, размер каталогов, копирование) используется пул с общей очередью каталогов и `par_for_chunks_mut` там, где работа чисто CPU.

### 2.7 Бюджеты

| Что | Бюджет | Как проверяем |
|---|---|---|
| Первый кадр после `l` | ≤ 16 мс | headless-тест на 100k-каталоге (FakeFs) |
| Тик UI (события + reducer + draw) | ≤ 8 мс | `std.perf.now_ns()`, тест-бюджет |
| Аллокации в `draw` | 0 | `@budget(max_heap_allocs: 0)` вокруг горячего пути |
| Событий на тик | ≤ 256 или 4 мс | лимит в цикле |
| Батч статов | ≤ 64 записи / 16 мс | коалесцирование в воркере |

---

## 3. Операции с файлами

### 3.1 План операции

Операция — это не «скопировать N файлов», а `Plan → Resolve → Execute → Verify → Commit`, с журналом на каждом шаге.

```blood
pub enum OpKind { Copy, Move, Trash, Delete, Mkdir, Rename, Symlink, Hardlink, Extract, Compress }

pub struct OpOptions {
    conflict: ConflictPolicy,   // Ask | Replace | Skip | Rename | Merge | Resume
    preserve: Preserve { mode: bool, times: bool, xattrs: bool, links: bool },
    durable: bool,              // fsync файла и каталога перед/после rename
    follow_symlinks: bool,      // по умолчанию false: ссылки копируются как ссылки
    verify: VerifyMode,         // None | Size | Hash (для move через границу устройства — Size+Hash)
    remove_source: bool,        // move: удалять источник только после verify
    on_error: ErrorPolicy,      // Pause | Skip | Abort
}

pub struct OpPlan {
    id: OpId,
    kind: OpKind,
    items: Vec<PlanItem>,
    total_bytes: u64,
    total_files: u64,
    conflicts: Vec<Conflict>,       // неразрешённые
    warnings: Vec<Warning>,         // «источник — симлинк», «нет прав на чтение», «setuid будет снят»
    dirs_to_create: Vec<VPath>,     // родители раньше детей
    dirs_touched: Vec<VPath>,       // для инвалидации кэша
    created_ns: u64,
}

pub struct PlanItem {
    src: VPath, dst: VPath,
    kind: EntryKind, size: u64, mtime: i64, mode: u16,
    inode: u64, dev: u64,
    action: ItemAction,             // Copy | Skip | Replace | Merge | RenameTo(Name) | Resume{ offset } | Link
    link_target: Option<Name>,      // для симлинков
    hardlink_of: Option<u32>,       // индекс более раннего элемента с тем же inode
    state: ItemState,               // Pending | Active{ offset } | Done | Skipped | Failed{ err }
}
```

**Две фазы, как в yazi (micro/macro):**
* *План* — быстрый обход: собирает элементы, считает байты, ловит «копирование каталога в самого себя», «источник == приёмник», «нет прав на чтение», «пересечение с другой активной операцией». Для больших деревьев план тоже асинхронный: сначала показываем «сканирование: 12 431 файл, 3,2 ГБ», кнопка «начать» активна, только когда план готов (или пользователь может запустить сразу, тогда прогресс будет без общего знаменателя).
* *Исполнение* — копировщики берут элементы из плана; порядок — по убыванию размера (лучше makespan и ETA), отображение — в исходном порядке.

**Проверки при планировании (обязательные):**
* `dst` внутри `src` (для каталогов) → отказ;
* `src == dst` по `(dev, inode)` → Skip;
* два элемента плана с одинаковым `dst` → конфликт;
* пересечение с уже идущей операцией (таблица блокировок по префиксу канонического пути) → ошибка «путь занят операцией #N»;
* файловая система приёмника read-only / нет места (через `statvfs` — P1) → предупреждение.

### 3.2 Конфликты

```blood
pub enum ConflictPolicy { Ask, Replace, Skip, Rename, Merge, Resume }
pub enum ConflictDecision { Replace, Skip, RenameTo(Name), Merge, Resume, ReplaceAll, SkipAll, Cancel }

pub struct Conflict {
    index: u32,             // индекс в plan.items
    src: VPath, dst: VPath,
    src_size: u64, dst_size: u64,
    src_mtime: i64, dst_mtime: i64,
    kind: EntryKind,        // Dir → доступны Merge/Skip/Replace; File → Replace/Skip/Rename/Resume
    newer: Newer,           // Source | Dest | Same
}
```

Правила:
* Конфликты обнаруживаются **на этапе плана**, диалог показывает список и «применить ко всем». Никакого молчаливого перезаписывания: `Replace` — только явный выбор пользователя (или `--replace` в командной строке).
* `Rename` — шаблон по умолчанию `name (1).ext`, `name (2).ext`; проверка существования через `fstatat` с `AT_SYMLINK_NOFOLLOW`, а не «на глаз».
* `Merge` для каталогов: сливаем содержимое, конфликты внутри — по тому же правилу.
* `Resume`: если рядом есть наш временный файл `.bloom-part-<opid>-<seq>` и его размер ≤ размера источника — продолжаем с offset (после сверки `mtime` источника с записью в журнале). Иначе — обычная копия.
* Если пользователь отменил диалог — операция целиком отменяется, ничего не тронуто.

### 3.3 Копирование с сохранением атрибутов

Порядок для одного обычного файла (всё через dirfd, без гонок по пути):

1. `src_fd = openat(src_dir, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)` — симлинк не разыменовываем никогда (он копируется как симлинк через `readlinkat`+`symlinkat`).
2. `tmp = ".bloom-part-<opid>-<seq>"` в **каталоге приёмника** (тот же mount → `rename` атомарен). `openat(dst_dir, tmp, O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC, 0o600)`.
3. Копирование: `std.os.copy_file_range_all(src_fd, dst_fd)` (в ядре; на поддерживающих ФС — reflink), с фолбэком на цикл `read`/`write` буфером 8 МиБ при `EXDEV`/`EINVAL`/`ENOSYS`. Каждые 8 МиБ — проверка отмены/паузы.
4. `fchmod(dst_fd, src.mode & 0o7777)` — **после** записи (иначе read-only файл не запишется).
5. `futimens(dst_fd, FileTimes { access, modified })` — из `st_atim`/`st_mtim` источника (в `std.os` есть `FileTimes`, `futimens`, `utimensat`).
6. xattr (P1, libc): `flistxattr` → `fgetxattr` → `fsetxattr`; ошибки на `security.*`/`trusted.*` — предупреждение, не отказ.
7. `sync(dst_fd)` при `durable`.
8. `renameat`/`renameat2` временного имени в целевое: `RENAME_NOREPLACE` если перезапись запрещена, обычный `rename` если разрешена, `RENAME_EXCHANGE` для свопа. В `std.os` есть константы `RENAME_NOREPLACE`/`RENAME_EXCHANGE`/`RENAME_EXCL`.
9. При `durable` — `sync(dst_dir)`.
10. Для `Move` в пределах устройства: `renameat` сразу (атомарно, без копирования), с фолбэком на копирование при `EXDEV`. Через устройство: копия → verify → `unlinkat(src)` **после** успешной проверки всех элементов; каталоги удаляются снизу вверх.

Детали:
* **Жёсткие ссылки**: если `nlink > 1`, запоминаем `(dev, inode) → dst` в плане и для второго вхождения делаем `linkat(dst_dir, prev_dst, dst_dir, name, 0)` вместо второй копии (сохраняем топологию). Иначе — две независимые копии.
* **Разреженные файлы** (P2): `SEEK_DATA`/`SEEK_HOLE` + `ftruncate` в конце.
* **Каталоги**: создаём с `mode`, копируем детей, `utimensat` каталогу ставим **после** детей (иначе mtime перетрётся), `chmod` — тоже в конце (read-only каталог иначе не даст писать).
* **Спецфайлы** (FIFO/socket/device): по умолчанию пропускаем с предупреждением; `mknod` — P2.
* **Симлинки**: `readlinkat` → `symlinkat`; для `follow_symlinks = true` — копируем цель, цикл ссылок ловим по счётчику переходов.
* **Верификация**: `Size` — сравнить размеры; `Hash` — xxh64 потока (P1) при `Move` через границу устройства; при `Copy` — по желанию.

### 3.4 Атомарность и откат

* **Один файл** — temp в каталоге приёмника + `rename`. Никогда не пишем прямо в целевое имя: прерванная копия не должна выглядеть как готовый файл.
* **Новое дерево** — копируем в `<dst>.bloom-tmp-<opid>` рядом, затем одним `rename` водружаем на место (если целевого каталога не было). Если целевой каталог существует (Merge) — переименовываем каждый файл по отдельности, а каталоги создаём заранее.
* **Отмена/ошибка** — откат по журналу: удаляем созданные нами файлы (в обратном порядке), удаляем временные, удаляем созданные пустые каталоги. Ничего чужого не трогаем: в журнале только то, что создали мы.
* **Крэш** — при старте журнал показывает операцию в состоянии `Running`; пользователю предлагается «докопировать» (если есть `.bloom-part` и план) или «откатить» (удалить созданное). Автоматически не удаляем ничего, кроме собственных temp-файлов старше суток.
* **Переименование с циклами** (A→B, B→A) — через временные имена: сначала все, чьё целевое имя свободно; оставшиеся (циклы) — во временные `.bloom-rn-<opid>-<i>`, затем в целевые. Для смены регистра на нечувствительной ФС — тот же приём.

### 3.5 Пауза, отмена, продолжение

```blood
pub enum OpState { Queued, Scanning, WaitingConflict, Running, Paused, Cancelling, Cancelled, Failed, Done }
```

* **Пауза** — воркер доходит до границы шага (8 МиБ файла / элемент плана) и ждёт на `WaitFlag`/`Condvar`-подобном примитиве (`std.sync.WaitFlag` с таймаутом). Текущий файл остаётся `.bloom-part` с известным offset; UI показывает «на паузе, 43%».
* **Отмена** — `CancelToken.cancel()`; воркер видит токен на границе шага, закрывает fd, по политике (`keep_partial`) оставляет или удаляет `.bloom-part`, откатывает созданное. Отмена большого файла на медленном диске может занять до одного шага (8 МиБ) — это честно показывается «останавливаем…».
* **Продолжение** — либо с паузы (тот же процесс), либо после перезапуска: операция из журнала с `keep_partial` и найденным `.bloom-part` → `Resume` в плане (сверка размера/времени источника). `copy_file_range` с offset позволяет не перечитывать начало.
* **Ошибка на элементе** — по `on_error`: `Pause` (по умолчанию: показать и ждать), `Skip` (записать в отчёт и идти дальше), `Abort` (откатить всё). Итог — отчёт: сколько скопировано, сколько пропущено, сколько ошибок и почему.

### 3.6 Прогресс и ETA

```blood
pub struct Progress {
    bytes_done: u64, bytes_total: u64,
    files_done: u64, files_total: u64,
    started_ns: u64,
    samples: Ring<(u64 /*ns*/, u64 /*bytes*/, u64 /*files*/)>,  // окно 5 с
}
```

* Источник истины — байты (для больших файлов) и файлы (для тысяч мелких). `bytes_total` известен из плана; если план ещё считается — показываем «сканирование», без процентов и ETA.
* **ETA**: скорость — EWMA по окну 5 с (или медиана последних 8 семплов — устойчивее к всплескам). ETA = остаток / скорость. Пока не прошло 1 с или сделано < 5% — показываем «—» (никаких «осталось 3 часа», которые потом становятся 4 минутами). Для мелких файлов ETA считается по файлам/с, а не по байтам/с.
* События — не чаще 10 Гц; UI рисует прогресс-бар отдельным компонентом, не перерисовывая список (как yazi: «frequent updates … rendered independently»).
* В списке задач: одна строка на операцию (иконка, имя, прогресс, скорость, ETA, пауза/отмена), плюс сводка «3 активных, 2 в очереди».

---

## 4. Корзина и undo

### 4.1 Корзина по freedesktop Trash spec 1.0

Расположение (в порядке выбора):

1. **Home trash**: `$XDG_DATA_HOME/Trash` (если `XDG_DATA_HOME` пуст — `~/.local/share/Trash`). Создаётся автоматически. Используется для файлов с того же устройства.
2. **Topdir**: для другого устройства — `$topdir/.Trash/$uid`, если `$topdir/.Trash` существует, **не является симлинком** и имеет sticky bit; иначе `$topdir/.Trash-$uid` (создаётся автоматически). Если оба варианта недоступны — либо home trash (копированием), либо отказ с явным предупреждением; **удалять без подтверждения нельзя**.
3. `$topdir` берём из `/proc/mounts` (самая длинная точка монтирования — префикс пути).

Структура: `$trash/files/` (сами файлы) и `$trash/info/` (метаданные). Имя в `files/` должно быть уникальным; `info/<то же имя>.trashinfo` — ровно с тем же именем плюс расширение.

```
$XDG_DATA_HOME/Trash/
  files/
    report.pdf
    report.pdf.1        # коллизия — не перезаписываем
  info/
    report.pdf.trashinfo
    report.pdf.1.trashinfo
  directorysizes
```

`.trashinfo` — desktop-entry-подобный INI:

```
[Trash Info]
Path=/home/u/docs/report.pdf
DeletionDate=2026-12-31T20:14:05
```

* `Path` — абсолютный (для home trash допустим и относительный от каталога, где лежит корзина, но мы пишем абсолютный), байты имени percent-кодируются по RFC 2396/3986 (как минимум `%`, управляющие, пробел, не-ASCII; декодируем при чтении). Хранить `Path` в UTF-8 нельзя — только percent-encoding сырых байт.
* `DeletionDate` — локальное время `YYYY-MM-DDThh:mm:ss`. При чтении принимаем и формат без дефисов из примера спеки (`20040831T22:32:08`).
* Лишние строки игнорируем; при повторе ключа берём первое вхождение (спека).
* **Порядок «в корзину»**: сначала атомарно создаём `info/<name>.trashinfo` через `openat(..., O_CREAT|O_EXCL)` (при коллизии — следующее имя `name.1`, `name.2`, …), пишем и `sync`, затем переносим файл в `files/<name>` (`renameat`, при `EXDEV` — копия во временное имя в `files/`, атрибуты после записи, `rename`, затем `unlinkat` источника). Если перенос не удался — удаляем info-файл. Спека требует именно такого порядка, чтобы два процесса не затёрли друг друга.
* **Восстановление**: читаем info, цель = `Path`; если занята — конфликт (Replace/Skip/Rename); `renameat` из `files/<name>`; при `EXDEV` — копия + unlink; удаляем info. Файл без info — «аварийный случай», показываем явно и не трогаем автоматически.
* **`directorysizes`** (спека §7): кэш размеров каталогов `[size] [mtime trashinfo] [percent-encoded-name]`, обновляется через temp + `rename`. Нужен, чтобы показывать объём корзины без `du` по миллиону файлов.
* **Очистка**: удаление элемента — `files/<name>` (рекурсивно), затем `info/<name>.trashinfo`; «Очистить корзину» — сначала `files/`, потом `info/`, потом `directorysizes`; ошибки прав — перечислить, а не молча проглотить.
* **Провайдер `TrashFs`**: read-only листинг по всем известным корзинам (home + topdir'ы из `/proc/mounts`), виртуальный столбец «откуда» из `Path`, действие «восстановить». Схема `VPath`: `trash:` (или `local:$trash/files/...` внутри — но лучше отдельная схема, чтобы корзина не смешивалась с обычным деревом).

### 4.2 Журнал операций и undo

Корзина — это защита пользователя; журнал — это движок undo/redo и восстановления после крэша.

* **Где**: `$XDG_STATE_HOME/bloom/journal.jsonl` (по умолчанию `~/.local/state/bloom/journal.jsonl`), ротация по 4 МБ / 10 000 записей, храним 5 файлов.
* **Формат**: JSONL, по строке на запись, структуры `@derive(std.Json)`. Пишем `op.begin` (с планом) → `item.done` (батчами по 32 элемента или 100 мс, `sync` на `op.commit`/`op.abort`) → `op.commit` или `op.abort`. Строка без завершающего `op.commit` при старте = незавершённая операция → предложение «докопировать/откатить».
* **Запись элемента**: `{ from, to, kind, size, mtime_ns, inode, dev, backup, undo }`, где `undo` — что делать при откате: `MoveBack`, `TrashCreated`, `DeleteCreated`, `RestoreFromTrash { trash_name }`, `RenameBack`, `None`.
* **Undo-стек** — в памяти (последние 100 операций) + восстанавливается из журнала при старте (последние 20). Новая мутирующая операция очищает redo-стек.
* **Инверсия по видам**:

| Операция | Undo | Обратимо? |
|---|---|---|
| Rename / массовое переименование | обратные `rename` в обратном порядке (циклы — через temp) | да |
| Copy | созданные копии → в корзину | да (через корзину) |
| Move | `move` обратно; при занятом пути — конфликт | да |
| Trash | восстановление из корзины по `trash_name` | да |
| Delete (навсегда) | — | **нет**, только явное подтверждение |
| Mkdir | `rmdir`, если пуст | да |
| Extract | извлечённое → в корзину | да |
| Compress | созданный архив → в корзину | да |

* **Проверка актуальности**: перед откатом элемента сверяем `inode`/`size`/`mtime` с записью; не совпало (файл изменили/переместили извне) — элемент помечается `Stale`, откат его пропускает и объясняет почему. Это тот же приём, что у `undo`-инструментов с «журналом, который не переигрывается вслепую».
* **Частичный откат**: пользователь может выбрать подмножество элементов операции; откат идёт в обратном порядке, при ошибке — компенсация уже откаченного (вернуть как было), а не «оставить как получилось».
* **Честность**: undo необратим для `Delete`, и это показывается в UI до подтверждения («Удалить навсегда? Отменить будет нельзя»).

---

## 5. Архивы как виртуальная ФС

### 5.1 Форматы и приоритеты

| Формат | P0 | Средства |
|---|---|---|
| zip (store/deflate, zip64) | чтение списка, извлечение | `pkg/zip` (`Archive.from_bytes`, `entries`, `bytes_at`), `std.compress.deflate` |
| tar (USTAR/PAX/GNU) | чтение списка, извлечение | `pkg/tar` |
| tar.gz / tar.zst | то же | `std.compress` (gzip, zstd) + `pkg/tar` |
| tar.xz | P1 | `pkg/xz` + `pkg/tar` |
| 7z | P2 | `pkg/xz` (LZMA/LZMA2) + BCJ-фильтры + разбор заголовка; solid-блоки |
| rar | не поддерживаем | честное «формат не поддерживается» |

Шифрованные архивы (zip crypto, 7z encrypted headers) на P0 — распознать и отказать с понятным сообщением. Пароли — P2.

### 5.2 Индекс архива

```blood
@derive(Copy, Eq)
pub enum ArchiveFormat { Zip, Tar, TarGz, TarXz, TarZst, SevenZ }

pub struct ArchiveEntry {
    name: Name, kind: EntryKind,
    size: u64, packed: u64, mtime: i64, mode: u16,
    crc: u32, method: u16, data_off: u64, flags: u32,
}

pub struct ArchiveIndex {
    format: ArchiveFormat,
    entries: Vec<ArchiveEntry>,
    sorted: Vec<u32>,           // по name, для range-поиска по префиксу
    dirs: Set<Name>,            // синтетические каталоги (архивы их часто не хранят)
    total_uncompressed: u64,
    state: IndexState,          // Partial (tar потоком), Complete
}
```

* **zip**: центральный каталог читаем с конца (`EOCD` в последних 64 КиБ + комментарий, затем zip64 locator при необходимости). `pkg/zip` даёт `Archive.entries`; для больших архивов не копируем весь файл в память — `mmap_ro_fd`/`mmap_ro_fd_at` из `std.os` (в `std.os` есть `BorrowedFd.mmap_ro_fd_at`) или потоковый ридер поверх `Archive.from_bytes` (см. риск §15.2).
* **tar**: последовательный проход по 512-байтным заголовкам, `pkg/tar` разбирает PAX/GNU-длинные имена; данные пропускаем `lseek` (для несжатого tar индекс строится за один проход без чтения содержимого).
* **сжатый tar**: индекс нельзя построить без распаковки потока — читаем один раз, запоминаем `(offset в распакованном потоке)`; при извлечении конкретного члена либо второй проход до нужного offset, либо (для частых обращений) распаковка в кэш.
* **7z**: заголовок в конце (next header), кодирование заголовка LZMA — сначала декодируем заголовок, потом строим индекс; solid-блок означает, что для одного члена нужно декодировать весь блок до него — поэтому извлечение одного файла из solid-архива может быть дорогим, это показывается в прогрессе.
* **Листинг каталога внутри архива**: `sorted` + бинарный поиск диапазона `prefix + "/"`, затем отфильтровать прямых детей (без следующего `/`). Синтетические каталоги — из `dirs`. Это O(log n + k), а не O(n) на каждый кадр.
* **Защита**: лимиты `max_entries` (1 000 000), `max_total_inflated` (по умолчанию 64 ГиБ или 200× размера архива), `max_ratio` (1000:1), `max_name_len` (4096); имя члена: запрет `\0`, абсолютных путей, `..`-сегментов, обратного слэша как разделителя (zip); нормализация и проверка, что итоговый путь остаётся внутри целевого каталога.

### 5.3 Пути и вложенность

* `archive:/abs/a.zip!/dir/file` — `inner` всегда относительный, без ведущего `/`, сегменты нормализованы.
* Вложенный архив: при входе в `a.zip!/b.tar` член `b.tar` извлекается в кэш `$XDG_CACHE_HOME/bloom/archives/<xxh64(архив,size,mtime,inner)>` и открывается как обычный `archive:` с `base` = путь в кэше. Глубина ≤ 3; на четвёртой — «слишком глубокая вложенность».
* Просмотр члена без распаковки всего: извлечь один член в кэш (лимит 32 МиБ), отдать превью; кэш ключуется по `(архив, size, mtime, member)`, так что повторный заход мгновенный. Это модель zippity: «browsing reads only the archive's listing; `l` copies that one member to a private cache and previews it».
* Операции внутри архива на P0 запрещены (read-only); попытка `rename`/`delete` внутри — понятная ошибка с предложением «извлечь».

### 5.4 Извлечение и упаковка

* **Извлечение** — обычный `OpPlan` (`OpKind.Extract`): элементы = члены архива, `dst` = цель + нормализованный `name`; конфликты/прогресс/отмена/журнал — те же, что у копирования. Каждый файл пишется в temp в целевом каталоге, затем `chmod`/`utimens`, затем `rename`. Симлинки из архива по умолчанию **не создаются** (предупреждение) — только по явному разрешению и только если цель внутри каталога извлечения.
* **Упаковка** — `OpPlan` (`OpKind.Compress`): источник = выделение, цель = `dest/name.zip|tar|tar.gz|tar.zst`. Пишем в `.bloom-tmp-<opid>` в каталоге назначения, затем `rename`. Отказ, если целевой файл лежит внутри одного из упаковываемых каталогов. Прогресс — по байтам источников; ETA — по скорости дефлатера.
* **Изменение архива** (P2) — только перепаковка в temp + атомарный `rename`; никаких «частично переписанных» zip.

---

## 6. Превью

### 6.1 Определение типа

Без `file(1)` и без внешних программ. Порядок:

1. `stat`: каталог → превью-листинг (первые N имён + «…»); симлинк → цель + превью цели (с ограничением глубины); FIFO/socket/device → текстовая карточка.
2. Расширение → подсказка класса (быстро, но не окончательно).
3. **Магия**: читаем первые 512 байт (`read_regular_bounded`/`pread`), таблица из ~60 сигнатур: PNG, JPEG, GIF, WebP, BMP, TIFF, PDF, zip (в т.ч. docx/xlsx/odt по наличию `mimetype`/`[Content_Types].xml`), gzip, xz, zstd, tar (по `ustar` на 257), 7z, rar, ELF, sqlite (`SQLite format 3`), mp3 (`ID3`/frame sync), flac, ogg, wav, mp4 (`ftyp`), webm/mkv, ttf/otf/woff.
4. Текст/бинарность: валидный UTF-8 (`std.bytes.validate_utf8`) и отсутствие NUL в первых 8 КиБ → текст; иначе бинарник (правило ripgrep: NUL = бинарник, поиск по файлу прекращается).
5. Всё прочее — `Binary` (hex-дамп первых 4 КиБ) или `Unsupported`.

Таблица магии — данные (встроенный файл), а не `if`-цепочка; покрывается тестами на каждый формат и на «мусор».

### 6.2 Лимиты

```blood
pub struct PreviewLimits {
    text_bytes: u64 = 64 * 1024,        // читаем не больше
    text_lines: u32 = 1000,
    text_line_cols: u32 = 512,          // длинные строки обрезаем с маркером
    image_bytes: u64 = 32 * 1024 * 1024,
    image_pixels: u32 = 64_000_000,     // защита от decompression bomb
    archive_entries: u32 = 10_000,
    archive_member_bytes: u64 = 32 * 1024 * 1024,
    binary_bytes: u64 = 4096,
    pdf_bytes: u64 = 16 * 1024 * 1024,  // P2
}
```

Всё настраиваемо; лимиты входят в ключ кэша (изменение лимита не должно отдавать старый результат). Для текста читаем не «файл целиком», а `min(text_bytes, ...)`; декодируем, берём строки, нужные для высоты панели + overscan (yazi: «only the first 10 lines are read and highlighted»). Подсветка — `pkg/syntax` (10 языков) только для видимых строк; ошибка лексера → плоский текст.

### 6.3 Кэш превью

* **В памяти**: LRU на 16–32 записи на панель (ключ включает `cols/rows`, потому что перенос строк и масштаб картинки зависят от размера панели).
* **На диске** (`$XDG_CACHE_HOME/bloom/preview/<xxh64(key)>`): только дорогое — уменьшенные картинки (как 2-проходный препроцесс yazi: сначала даунскейл до `max_w×max_h` с потерями, потом масштаб под панель), индексы архивов, подсветка больших файлов. Ключ: `(VPath, size, mtime_ns, cols, rows, theme_id, limits_hash, cell_px_w, cell_px_h)`. Инвалидация — по `size/mtime`; вытеснение — по общему объёму (256 МБ) и возрасту.
* Картинки: `pkg/image` (`decode`, `decode_into`, `Caps`, `png_encode`, `bmp_encode`) — декодирование и ресайз в `preview`-воркере; в UI отдаём уже готовый буфер `(rgba, w, h)` и просим фронтенд показать (kitty graphics / sixel в TUI, `v.image` в `pkg/ui`). Ядро не знает про протокол вывода.

### 6.4 Отмена и конкурентность

* У панели свой `preview_gen`; при каждом перемещении курсора `gen += 1`, старая задача становится устаревшей. Воркер проверяет `Atomic`-тикет перед чтением, после чтения, каждые 64 строки подсветки и каждые N строк декодера картинки.
* `PreviewReady` с чужим `gen` отбрасывается в UI. Никакой очереди «догоняющих» превью: при быстром `jjjjj` выполняется только последнее (yazi: «previous preview task … will be discarded directly»).
* Preload следующего элемента списка (следующая строка) — Low-приоритет, только если панель простаивает.

---

## 7. Поиск

Три режима, все — через `Query` и один результат-поток.

```blood
pub enum Query {
    Name    { text: str, fuzzy: bool, case: CaseMode },       // фильтр текущего листинга
    Glob    { pattern: str, recursive: bool },                 // по имени/пути
    Content { regex: str, case: bool, word: bool, max_per_file: u32 },
    Filter  { min_size: Option<u64>, max_size: Option<u64>, newer_than_ns: Option<i64>, ext: Vec<str> },
}
```

### 7.1 Инкрементальный поиск по имени (фильтр)

* Идёт по уже загруженному `DirListing` — никакого I/O.
* Предфильтр: свёрнутые (case-fold) имена лежат в арене; подстрока ищется `memchr`-подобным сканом по байтам (в `pkg/regex` есть `fast_lit_find_from`/`fast_icase_find_from` для литералов). Это отсекает 99% на 100k за единицы миллисекунд.
* Если `fuzzy` — скоринг `pkg/fuzzy` только по кандидатам (или по всем, если подстрока пустая), топ-5000 по счёту; диапазоны подсветки считаются при отрисовке.
* Бюджет 8 мс на тик: если не уложились — сохраняем курсор скана в состоянии и продолжаем на следующем тике (результаты дописываются, список не дёргается). Пустой запрос возвращает исходный порядок.
* Результат фильтра — `order: Vec<u32>` плюс `match_ranges` для видимых строк; `n/N` переходят по совпадениям.

### 7.2 Рекурсивный поиск по имени и glob

* Воркер обходит дерево итеративно (свой стек `DirFd`, `open_dir_at_nofollow` для детей — не следуем симлинкам, не зацикливаемся), начиная с текущего каталога; `xdev` по умолчанию включён (не уходим на другие ФС), псевдо-ФС (`/proc`, `/sys`, `/dev`) исключены.
* **Glob**: `*` (в пределах сегмента), `?`, `**` (любая глубина), `[a-z]`, `{a,b}`; компилируется один раз в матчер (свой, для `**` — рекурсивный; либо `pkg/regex` после трансляции). Регистр — по `caps.case_sensitive` ФС.
* **Исключения** по умолчанию: `.git`, `node_modules`, `target`, `.cache`, `__pycache__`, корзины; пользовательские `exclude` из конфига; `.gitignore`/`.ignore` — только внутри git-репозитория и по переключателю «уважать ignore» (файловому менеджеру нужен и режим «показать всё»). `pkg/walk` умеет обходить с `.gitignore`, но для UI-поиска нужен свой обход с отменой и стримингом.
* Результаты — батчами по 512 или 16 мс; лимит 100 000 совпадений или 10 с; отмена по `search_id`. В шапке — «найдено 342, просмотрено 18 902 файлов, 12 каталогов пропущено (нет прав)».

### 7.3 Поиск по содержимому

Без `rg`: свой движок на `pkg/regex` (Aho-Corasick для набора литералов, `fast_lit_*` для одиночного) и `par_for_chunks_mut` для CPU-этапа.

* Обход тот же, что в 7.2; файлы фильтруются по размеру (по умолчанию ≤ 16 МиБ, больше — только по явному «искать везде»), по типу (бинарники пропускаются после первого NUL в первых 8 КиБ), по исключениям.
* Чтение — 64 КиБ чанками с перекрытием на длину паттерна; если паттерн — литерал, сначала `fast_lit_find_from`, regex запускается только на кандидатах. Это архитектура ripgrep: литеральные оптимизации + потоковый буфер с постоянной памятью + ранний выход на бинарнике.
* Для каждого файла: до `max_per_file` совпадений (по умолчанию 3); для каждого — номер строки (считаем `\n` в чанке), колонка, текст строки (обрезка до 200 колонок). Строка результата: `path:line:col: text`.
* Параллелизм: координатор раздаёт файлы пачками по 32–64; воркеры `par_for_chunks_mut` возвращают пачки результатов через ограниченный канал (backpressure). Отмена — тикет в `Atomic`.
* Прогресс: «просмотрено 1 204 файлов, 87 совпадений»; ETA не показываем (объём неизвестен до обхода) — показываем скорость файлов/с.

### 7.4 Язык запросов (P2)

`name:`, `ext:`, `size:>1M`, `mtime:<7d`, `content:"..."`, `in:dir` — парсер в AST `Filter`, комбинируемый с glob/name. На P0 достаточно префиксов в строке поиска: `/` — фильтр имён, `?` — рекурсивный glob, `g` — содержимое.

---

## 8. Массовое переименование

### 8.1 Модель

```blood
pub enum RenameOp {
    Replace  { find: str, with: str, regex: bool, case: CaseMode, whole: bool },
    Template { pattern: str },                       // "{n:03} - {stem}{ext}"
    Number   { start: u64, step: u64, pad: u8, position: NumberPos, template: str },
    Case     { mode: CaseMode },                     // lower | upper | title
    Editor,                                          // P1: $EDITOR
}

pub struct RenameItem { src: VPath, old_name: Name, new_name: Name, status: RenameStatus }
pub enum RenameStatus { Ok, Unchanged, Invalid { why: str }, Duplicate { with: u32 }, Exists, CaseOnly }
pub struct RenamePlan { items: Vec<RenameItem>, errors: u32, conflicts: u32 }
```

### 8.2 Шаблоны

Поля: `{name}` — полное имя, `{stem}` — без расширения, `{ext}` — расширение с точкой, `{n}` / `{n:03}` / `{n:3:1:4}` (старт, шаг, ширина), `{date:%Y%m%d}` — из `mtime`, `{size}`, `{parent}`, `{upper:...}`/`{lower:...}`/`{title:...}`, `{{`/`}}` — литералы. Парсер один раз разбирает шаблон в токены, форматтер применяет к элементу. Неизвестное поле — ошибка парсера, а не пустая строка.

### 8.3 Regex

`pkg/regex`: совпадение по всему имени, замена с `$1`/`${name}`; флаг «только по расширению» / «по основе»; невалидный regex — ошибка под полем ввода, превью не строится. Ошибка в захвате (`$9` при одной группе) — `Invalid`.

### 8.4 Нумерация

`start`, `step`, `pad`, позиция (префикс/суффикс/в шаблоне), порядок = текущий порядок отображения (явно фиксируется в плане, чтобы превью не «прыгало» при сортировке), расширение сохраняется, если не сказано иное.

### 8.5 Валидация и превью до применения

* Для каждого элемента: имя непустое, без `/` и `\0`, ≤ 255 байт (NAME_MAX), не `.`/`..`; дубликаты внутри пакета → `Duplicate`; существующий файл вне пакета → `Exists`; смена только регистра → `CaseOnly` (пометка, требует temp-шага).
* Превью — таблица «# | было | станет | статус», обновляется с дебаунсом 100 мс; строки со статусом ≠ `Ok/Unchanged` подсвечены, кнопка «Применить» неактивна, пока есть `Invalid`/`Duplicate`. Показываем первые 2000 строк и «+N ещё», но валидируем все.
* Применение — `RenamePlan` → `OpPlan` → двухфазное переименование (свободные цели → temp для циклов → цели), один `op` в журнале, один Undo на весь пакет. Ошибка на середине — обратные переименования выполненных, отчёт «X переименовано, Y не удалось: причина».
* «Редактор» (P1): выгрузить список «старое\tновое» в `$EDITOR`, разобрать обратно (модель ranger `bulkrename`/`vimv`), прогнать через ту же валидацию и превью.

---

## 9. Хеши и дубликаты

### 9.1 Алгоритм

* **xxh64** (`std.hash.xxh64`, потоковый `std.hash.Xxh64.new(seed)/update/finish`) — для отпечатков и группировки. Быстрый, не криптостойкий; для дедупликации достаточно, а для «удалить наверняка» — финальная побайтовая сверка (P0) или BLAKE3 (`std.hash.Blake3`, `blake3`) перед удалением (P1).
* **FNV-1a не используем** для файлов: слабое распределение и коллизии на коротких префиксах; для in-memory таблиц хватает `Map`/`Set` (они хешируют сами).
* Воронка (как jdupes/rmlint/fclones):
  1. Обход: только обычные файлы, `nlink == 1` (иначе ключ — `(dev, inode)`), размер ≥ `min_size` (по умолчанию 1 байт; 0-байтные — отдельная группа или исключены).
  2. Группировка по размеру: `Map<u64, Vec<u32>>`; группы < 2 отбрасываются — это отсекает почти всё.
  3. Частичный хеш: первые 4 КиБ (и последние 4 КиБ для файлов > 64 КиБ) — xxh64; группы < 2 отбрасываются.
  4. Полный xxh64 потоком (8 МиБ буфер); группы < 2 отбрасываются.
  5. Побайтовая сверка (при действии «удалить/связать»): `memcmp` чанками; расхождение — значит коллизия хеша, группа распадается.
* Прогресс: байты на этапах 3–4; отмена по тикету; приоритет Low; `hash`-воркеры — CPU (`par_map_dynamic`), чтение — в `fork`-воркере (см. §2.1).

### 9.2 Кэш хешей (P1)

`$XDG_CACHE_HOME/bloom/hashes` — таблица `(dev, inode, size, mtime_ns) → xxh64` (можно на `pkg/bsqlite` или собственном бинарном формате). Инвалидация — по несовпадению `size/mtime`. Это превращает повторный прогон по 1 ТБ в секунды.

### 9.3 Представление

* «Дерево дублей»: группа → представитель (эвристика: самый короткий путь, затем самый старый mtime, затем первый по сортировке) + копии; сортировка групп по «зря занятым байтам» (`(n-1) * size`).
* Действия: «выделить все, кроме представителя», «в корзину», «заменить жёсткой ссылкой» (P2), «заменить симлинком» (P2). Автоудаления нет; удаление — только в корзину и только по явному действию. Показываем «освободится X».
* Ручное переключение представителя (клик/пробел) меняет, что попадёт под «выбрать копии».

---

## 10. Ввод и клавиатура

### 10.1 Модель

```blood
pub enum Mode { Normal, Visual, Insert, Command, Search, Operator(Op), Confirm, Tasks, Help }
pub struct KeyEvent { code: KeyCode, mods: Mods, repeat: u32 }   // repeat — из kitty-протокола, если есть
pub struct Binding { mode: Mode, seq: Vec<Key>, action: Action, desc: str }
pub struct Keymap { trie: Trie, leader: Key, timeout_ms: u32, pending: Vec<Key>, count: Option<u32> }
```

* **Стек мод**: `Normal` (навигация/операции), `Visual` (выделение), `Insert` (текстовое поле), `Command` (`:`), `Search` (`/`, `?`, `g`), `Operator`-pending (`d`, `y`, `c`, `>`), `Confirm` (диалог), `Tasks` (панель задач), `Help`.
* **Keymap** компилируется при старте в trie: `(mode, keyseq) → Action`. Пользовательские переопределения из TOML (`[keys.normal] "gd" = "preview_top"`); конфликты (одинаковый seq на разные действия) — ошибка загрузки с указанием строк. Leader (по умолчанию пробел) разворачивается при загрузке: `"<leader>f"` → `" f"`; после префикса, который является началом более длинного seq, ждём `timeout_ms` (800 мс), затем срабатывает короткое действие.
* **Count**: цифры в `Normal`/`Visual` до действия (`3j`, `12G`, `5dd`); `0` — отдельное движение в начало строки; счётчик передаётся в `Action` как `count: u32` (ограничение, например 1e6, чтобы `999999999j` не вешал).
* **Повтор**: `.` повторяет последнее мутирующее `(Action, count)`; хранится в состоянии, не в конфиге.
* **Макросы** (P2): `q<reg>` — запись нормализованных `KeyEvent` до `q`; `@<reg>` — воспроизведение через тот же диспетчер с лимитом (10 000 событий) и отменой; `@@` — повтор последнего. Хранить в `$XDG_STATE_HOME/bloom/macros/<reg>.keys` как последовательность ключей, а не как `Action`, чтобы воспроизведение уважало текущие биндинги.
* **Регистры/метки**: `"a` — регистр для yank/paste (P1), `m<a-z>` — локальная метка, `'` — переход, `M` — глобальные закладки.
* **Ввод текста**: readline-подобные `Ctrl-A/E/W/U/K`, `Alt-B/F`, `Ctrl-W`; `Esc` — отмена и возврат в `Normal`; `Enter` — подтвердить; история по типам (`:`, `/`, `g`).
* **Отмена операций**: `Esc` отменяет поиск/ввод/ожидание seq; `Ctrl-C` при активной операции — диалог «отменить операцию?», иначе — подтверждение выхода.
* **Мышь** (P1): клик — выбрать, двойной — войти, колесо — прокрутка; колесо над превью — прокрутка превью.
* **Which-key**: если префикс висит > 400 мс — подсказка доступных продолжений внизу.

### 10.2 Базовые биндинги (vi-совместимые)

`h/j/k/l`, `gg/G`, `Ctrl-U/D`, `Ctrl-F/B`, `/` фильтр, `n/N`, `v` visual, `Space` выделить, `Tab`/`Shift-Tab` панели, `Enter`/`l` войти, `Backspace`/`h` вверх, `d` (в корзину), `D` (удалить навсегда, с подтверждением), `y`/`p`, `c`/`r` переименовать, `R` массовое переименование, `a` создать, `m` mkdir, `u`/`Ctrl-R` undo/redo, `z` скрытые, `s` сортировка, `:` команда, `?` помощь, `q` выход. Стрелки/Home/End/PgUp/PgDn работают всегда.

---

## 11. Темы и иконки

### 11.1 Тема

```blood
pub struct Palette {
    bg: Color, fg: Color, dim: Color, muted: Color,
    accent: Color, ok: Color, warn: Color, err: Color, info: Color,
    sel_bg: Color, sel_fg: Color, cursor_bg: Color, cursor_fg: Color,
    border: Color, match_bg: Color, match_fg: Color,
}
pub struct Style { fg: Option<Color>, bg: Option<Color>, bold: bool, italic: bool, underline: bool, dim: bool }
pub struct Theme {
    id: str, palette: Palette,
    kinds: [Style; 12],      // Dir, Exec, Symlink, BrokenLink, Archive, Image, Video, Audio, Doc, Code, Hidden, Other
    ui: UiStyles,            // status, tabs, preview, borders, progress, dialog, search
    icons: IconMode,         // Nerd | Unicode | Ascii
}
```

* **Семантические роли, не цвета**: код рисует `theme.kinds[entry_class]`, а не `Color.rgb(0x89b4fa)`. Смена темы не трогает код.
* Три встроенные темы (dark, light, high-contrast) + пользовательские TOML (`pkg/toml`). Горячая перезагрузка по watch конфига.
* Деградация цветов: truecolor → 256 → 16 → mono. Определяем по `COLORTERM`/`TERM` и приводим к ближайшему в палитре при загрузке (таблица квантования), а не в каждом кадре. `NO_COLOR` → mono-тема.
* `pkg/ui/tokens` — общий источник токенов для TUI и GUI (размеры, отступы, цвета), чтобы две оболочки выглядели одинаково.

### 11.2 Иконки

* Таблица — данные (`icons.tsv`): `(шаблон имени | расширение) → (глиф, класс)`. Порядок поиска: точное имя (`Makefile`, `.gitignore`, `Cargo.toml`) → расширение (в нижнем регистре) → класс по умолчанию.
* Режимы: `Ascii` (без глифов, только цвет и суффикс `/` у каталогов), `Unicode` (символы вроде `▸`, `·`, `◆`), `Nerd` (PUA-глифы Nerd Fonts). По умолчанию — `Unicode`: Nerd-шрифт в терминале не определить, а «тофу» вместо иконки хуже, чем аккуратный символ. `Nerd` включается явно.
* Ширина: глиф всегда с пробелом; ширину считаем `s.str_width()` (как `pkg/terminal`), а не по `wcwidth` для PUA. Если терминал отдаёт ширину 2 — откатываемся на `Unicode` для этой строки (Nerd Fonts предупреждают про double-width и про `Nerd Font Mono`).
* Иконка никогда не является единственным признаком типа: цвет + суффикс (`/`) + текстовая колонка типа в деталях. Слепые пользователи и монохромные терминалы не должны терять информацию.

---

## 12. Тестируемость без экрана

### 12.1 Ядро без экрана

* `bloom.core` не зависит от `std.sys.Fs`; всё внешнее приходит как `AppEvent`/`Effect`. Тест = `(state, key events, fake events) → assert state + assert effects`.
* **FakeFs** — реализация `Backend` в памяти: дерево `Map<Name, Node>`, где `Node` = файл (байты), каталог, симлинк, fifo; с `mode`, `mtime`, `nlink`, `dev/inode`; умеет инжектировать: `NotFound`, `PermissionDenied`, `CrossDevice`, `NoSpace`, `EINTR`, короткие чтения, задержку `stat` на заданных путях (для проверки отмены и «UI не блокируется»), счётчики вызовов (`stat_calls`, `read_calls`). Не-UTF-8 имена — первоклассные (это байты).
* **FakeClock** и детерминированный планировщик: `blood test --engine vm` гоняет `std.tasks.Deterministic` на файберах, `SimClock` двигает время — ETA/дебаунсы/таймауты тестируются без `sleep`.
* **Проверка «UI не делает I/O»**: `FakeFs` считает вызовы; тест «открыть 100k-каталог, прокрутить 20 экранов» проверяет, что все `stat` пришли из `stat`-воркера, а `draw` не вызвал ни одного. Дополнительно — запрет на уровне `caps` (§0).

### 12.2 Headless-кадр

* **TUI**: `tui.TestApp` (или `tui.Runtime.new` + `rt.render`/`rt.flush` в буфер) рендерит кадр в сетку ячеек заданного `cols×rows`; ячейки сериализуются в стабильный текст: одна строка на ряд, SGR отброшен, ширина ячейки учитывается. Это «золотой кадр», который читается в diff глазами.
* **GUI**: `ui.Window.headless(.Dark)` + `ui.FakeShell` + `ui.OutlineText` (из `blood guide ui`) — тот же принцип для `pkg/ui`.
* **PNG-голдены** — только там, где важна пиксельная картинка: тема (цвета/подсветка), масштабирование превью-картинки, fallback иконок. Растеризатор «сетка ячеек → PNG» строится на `pkg/image` (`png_encode`) с встроенным bitmap-шрифтом 8×16; сравнение — `pkg/image` diff (`DiffOptions.within(tolerance)`, `DiffReport`), как в bscreen. Порог: текст — точное совпадение, PNG — `within(0..2)`.
* Детерминизм: `TZ=UTC`, `LANG=C.UTF-8`, фиксированные `HOME`/`XDG_*` во временном каталоге (никогда не настоящий `~/.local/share/Trash`), фиксированное время, фиксированный размер терминала, `--update` для перезаписи базлайнов.

### 12.3 Сценарии и свойства

* **Сценарии** (интеграционные): скрипт `[keys] → [events] → [expected frame/state]`. Пример: «открыть 100k-каталог; `j j j`; проверить, что чанки с gen=1 отброшены и ни один `stat` не ушёл для старой страницы»; «скопировать дерево; на 50% `Esc`; проверить, что temp удалены и журнал содержит `abort`».
* **Property-тесты** (`pkg/verify`): `parse(format(VPath)) == VPath`; `parent`/`child`; glob-матчер против эталонной реализации; планировщик переименований даёт перестановку без циклов и без потерь; `trashinfo` encode/decode round-trip на случайных байтах (включая `%`, `\n`, не-UTF-8); шаблон переименования (parse/format); прогресс/ETA монотонны и не перескакивают.
* **Фаззинг**: парсеры zip/tar/7z (случайные и повреждённые входы — должны падать с `FsError`, не с OOM/паникой), парсер `.trashinfo`, парсер шаблонов, glob.
* **Перф-тесты**: 100k-каталог в `FakeFs`; первый кадр ≤ 16 мс; сортировка 100k ≤ 20 мс; фильтр по имени на каждый символ ≤ 8 мс; копирование 1 ГиБ из `/dev/zero`-подобного источника — скорость и отсутствие лишних аллокаций (`@budget(max_heap_allocs: 0)` в горячих путях).

---

## 13. Структура репозитория и манифесты

```
bloom/
  workspace.blood              # Workspace { members: ["pkg/*", "app", "testkit"] }
  pkg/core/                    # caps: []            модель, reducer, Action, Effect, VPath, Name
  pkg/fs/                      # caps: [.Fs, .Clock] Local/Archive/Trash бэкенды, DirCursor, stat
  pkg/trash/                   # caps: [.Fs]         trashinfo, directorysizes, TrashFs
  pkg/journal/                 # caps: [.Fs]         JSONL-журнал, undo/redo, recovery
  pkg/archive/                 # caps: [.Fs]         zip/tar/7z индексы, извлечение, упаковка
  pkg/preview/                 # caps: [.Fs]         магия, лимиты, кэш, подсветка
  pkg/search/                  # caps: [.Fs]         фильтр, glob, обход, grep
  pkg/rename/                  # caps: []            шаблоны, regex, нумерация, план
  pkg/dedupe/                  # caps: [.Fs]         воронка, хеш-кэш
  pkg/keys/                    # caps: []            keymap, моды, счётчики, макросы
  pkg/theme/                   # caps: []            палитры, стили, иконки
  pkg/tui/                     # caps: [.Env]        draw/on для pkg/tui (TestApp в тестах)
  app/                         # caps: [.Fs,.Clock,.Env,.Stdio,.Tty]  main, воркеры, PoolTasks
  testkit/                     # FakeFs, FakeClock, фикстуры, растеризатор
```

```blood
// pkg/core/package.blood — ядро физически не может делать I/O
Package { name: "bloom.core", version: "0.1.0", caps: [], deps: [] }

// app/package.blood — эскиз; набор caps уточнить при сборке
Package {
    name: "bloom"
    entry: "bloom.main"
    caps: [.Fs, .Clock, .Env, .Stdio, .Tty]
    deps: [
        Dep { name: "bloom.core", source: .Path { path: "../pkg/core" } }
        Dep { name: "bloom.fs", source: .Path { path: "../pkg/fs" } }
        Dep { name: "tui", source: .Blood, caps: [.Env], allow_ffi: true }
    ]
}
```

Правило зависимостей: `core` не зависит ни от чего, кроме `std`; `fs`/`trash`/`journal`/`archive`/`preview`/`search`/`dedupe` зависят от `core`; `tui` зависит от `core` (только чтение состояния); `app` собирает всё и владеет воркерами. Никакой пакет, кроме `app`, не `provide`-ит `Host`/`PoolTasks`.

---

## 14. Приоритеты

### P0 — минимально полноценный менеджер

| Блок | Что именно |
|---|---|
| Модель | `Name` (байты), `FileEntry`, `DirListing`, `VPath` (Local), `Backend` enum, `FsError`, `BackendCaps` |
| Листинг | `DirFd`+`DirCursor` чанками; ленивый `stat` по видимой странице; сортировка по имени; кэш с `sig`; отмена по `gen`; preload соседей |
| Операции | Copy/Move/Trash/Delete/Rename/Mkdir: план, конфликты, прогресс, отмена, temp+rename, сохранение mode/mtime, move через `renameat`/`EXDEV`-фолбэк, журнал |
| Корзина | home trash + topdir по спеке; `info` сначала и `O_EXCL`; percent-encoding; `Path`/`DeletionDate`; восстановление; очистка; листинг `TrashFs` |
| Undo | журнал JSONL; undo/redo для rename/move/copy/trash/mkdir; проверка актуальности; восстановление после крэша |
| Превью | определение типа (магия+UTF-8+NUL); текст (лимиты, санитизация); картинки через `pkg/image`; листинг архивов; кэш в памяти; отмена по тикету |
| Поиск | инкрементальный фильтр имён; рекурсивный glob; исключения по умолчанию |
| Переименование | шаблоны, нумерация, превью-таблица, валидация, двухфазное применение, один undo |
| Ввод | моды Normal/Visual/Insert/Command/Search/Confirm; vi-биндинги; count; leader; timeout; readline в полях |
| Темы | палитра+классы, 3 встроенные темы, деградация цветов, Unicode-иконки |
| Тесты | FakeFs, FakeClock, сценарные тесты, текстовые голдены, property-тесты VPath/trashinfo/rename |

### P1 — «флагман»

| Блок | Что именно |
|---|---|
| Операции | пауза/продолжение (в т.ч. после рестарта), xattr, жёсткие ссылки, verify по хешу, `durable` (fsync), отчёт об ошибках |
| Архивы | zip/tar/tar.gz/tar.zst: чтение, листинг, извлечение, упаковка; вложенные архивы через кэш; лимиты/защита |
| Поиск | содержимое (regex, литеральные оптимизации, `par_for_chunks_mut`), фильтры size/mtime/ext |
| Превью | дисковый кэш (2-проходные картинки), подсветка `pkg/syntax`, hex-дамп, pdf-текст |
| Дубликаты | воронка size→partial→full xxh64→сверка; дерево групп; «в корзину»; кэш хешей |
| Переименование | regex-режим, редактор (`$EDITOR`), «только расширение/основа» |
| ФС | inotify-watch видимых каталогов + overflow-recovery; `watch`-провайдер; удалённые ФС (sftp) — начало |
| Ввод | макросы, метки/закладки, регистры, which-key, мышь |
| Темы | Nerd-иконки (явный режим), горячая перезагрузка, пользовательские темы |
| Тесты | PNG-голдены (тема, превью, иконки), фаззинг архивов/trashinfo, перф-бюджеты в CI |

### P2 — расширения

7z (и solid-блоки), запись в архивы (перепаковка), rar (только сообщение), sftp/webdav/fuse-провайдеры, pdf/видео-превью, дедупликация жёсткими ссылками, язык запросов, плагины (скриптовый слой), многопанельность/синхронные панели, вкладки с сохранением сессии, `mknod`, разреженные файлы.

---

## 15. Риски и как их снимать

| # | Риск | Последствие | Мера |
|---|---|---|---|
| 1 | **Имена не в UTF-8** | потеря/искажение имён, падения на `str` | байтовая модель `Name` с первого дня; все syscalls — `*_bytes`; `display()` только для UI; тесты с CP1251/latin-1 именами |
| 2 | **`pkg/zip` работает с `[u8]` целиком** | большие архивы в памяти, OOM | лимит на размер архива для P0; для больших — `mmap_ro_fd_at` или потоковый ридер поверх `from_bytes`; замерить до релиза |
| 3 | **Дрейф API Blood** (0.0.23 vs 0.0.28: манифест bscreen уже не парсится 0.0.23) | сборка ломается на другом компиляторе | `toolchain: "0.0.23"` в `workspace.blood`; CI на закреплённой версии; `caps`/`Grant` перепроверять при обновлении |
| 4 | **`stat` на медленных ФС** (FUSE/NFS) | зависание воркеров, «залипший» UI | `statx` + `AT_STATX_DONT_SYNC`; stat только видимой страницы; таймаут-бюджет на батч; отдельный пул; отмена по `gen`; тест с FakeFs-задержкой |
| 5 | **Нет обёрток в `std`**: xattr, inotify, `renameat2`, `flistxattr` | придётся идти в libc FFI | `allow_ffi` в манифесте только для `pkg/fs`; изолировать FFI в один модуль с безопасной обёрткой; тесты на glibc; при отсутствии — graceful degradation (xattr пропускаем с предупреждением) |
| 6 | **Линеарность Blood** (`Channel`, `Sink`, `Task`, `Shared`; замыкания не захватывают; колбэки не пишут `needs`) | утечки/ошибки check, неудобный доступ к сервисам из `on` | один владелец канала в `main`; `sink.share()` в воркеры; `release` на выходе; контекст сервисов — в состоянии, передаётся в колбэк параметром; `scope` как единственная точка join |
| 7 | **Отмена не прерывает syscall** | «отменённая» задача держит поток до конца чтения | шаг ≤ 8 МиБ / 1024 записи; неблокирующие чтения там, где это важно; честный статус «останавливаем…»; не обещать мгновенную отмену |
| 8 | **Шторм событий на 100k** | UI не успевает, память | батчи статов (64/16 мс), лимит событий на тик, коалесцирование прогресса 10 Гц, `try_send` с отбрасыванием Low-приоритета |
| 9 | **Корзина: кросс-девайс и права** | медленное «удаление», отказ на чужих файлах | по спеке: home trash или topdir; копия с атрибутами после записи; предупреждение и выбор «удалить навсегда / оставить»; не удалять без подтверждения |
| 10 | **Потеря данных** | undo/delete/архивы | temp+rename; verify перед `unlink`; `O_NOFOLLOW` и `*at`; запрет `..`/абсолютных путей в архивах; лимиты распаковки; удаление только в корзину; журнал пишется до действия |
| 11 | **UI-поток случайно вызывает I/O** | фризы на ровном месте | `caps: []` у `core`/`tui` (компилятор не даст); счётчики вызовов в FakeFs; тест «draw без I/O» |
| 12 | **Терминальные протоколы картинок** | превью ломает экран | ядро отдаёт только буфер; вывод — за фронтендом; блокировка stdout на время вывода (как в yazi); fallback — текстовая карточка |
| 13 | **Иконки Nerd Fonts** | «тофу», съехавшая вёрстка | по умолчанию Unicode; Nerd — явно; ширина через `str_width`; иконка не единственный признак типа |
| 14 | **7z** | недооценённый объём работ | только P2; начинать с `pkg/xz` и несжатых/не-solid архивов; явный отказ для шифрованных/неподдерживаемых |
| 15 | **Кэш и инвалидация** | показ устаревших данных | `sig` (dev/ino/mtime/size); stale-while-revalidate; inotify + overflow-recovery; инвалидация после своих операций; ключи кэша включают лимиты/размер панели |

---

## 16. Источники

1. freedesktop.org, *Trash Specification 1.0* (2014-01-02) — расположение корзин, `files/`+`info/`, формат `.trashinfo` (`Path` percent-encoded, `DeletionDate`), порядок «info сначала и атомарно через O_EXCL», `directorysizes`, topdir-правила. https://specifications.freedesktop.org/trash/latest/
2. Yazi, *Why is Yazi fast?* (2023-10-29) — chunked loading, preload, discardable-задачи, приоритеты (5 micro / 10 macro воркеров, 3 уровня), micro/macro для копирования, независимый рендер прогресса. https://yazi-rs.github.io/blog/why-is-yazi-fast/
3. Yazi, *Task Scheduler* (DeepWiki) — `Scheduler`/`Worker`, очереди file/plugin/fetch/size/process, `Progress`, `Tasks`. https://deepwiki.com/sxyazi/yazi/5.3-task-scheduler
4. Yazi README — async I/O, VFS, multi-tab, plugin system. https://github.com/sxyazi/yazi
5. zippity — просмотр архивов как папки: листинг из индекса, извлечение одного члена в кэш для превью, вложенные архивы. https://github.com/hawkff/zippity
6. lf README — «asynchronous IO operations to avoid UI locking», server/client. https://github.com/gokcehan/lf
7. ranger issue #2027 — синхронный `stat` всех записей и зависания на медленном FUSE; сравнение с асинхронным lf. https://github.com/ranger/ranger/issues/2027
8. ranger man page — `bulkrename`, `preview_max_size`, vi-биндинги. https://ranger.github.io/ranger.1.html
9. jdupes(1) — алгоритм: size → partial hash (4K) → full hash → byte-by-byte. https://manpages.debian.org/testing/jdupes/jdupes.1.html
10. *How duplicate file finders actually work: size, partial hashes, then the full read* — воронка и инструменты (fclones/rmlint/jdupes). https://dev.to/softjoo/how-duplicate-file-finders-actually-work-size-partial-hashes-then-the-full-read-768
11. `undo` — журнал в SQLite, корзина для удалений, стек undo/redo, проверка «устаревшего журнала», компенсация при частичном откате. https://github.com/nvrmnd-png/undo
12. Directory Opus, *Tracking and Undoing File Operations* — undo-лог, sequential undo, redo-список. https://docs.dopus.com/doku.php?id=file_operations:tracking_and_undoing_file_operations
13. Cmdr features — пауза/продолжение/откат, журнал операций, multi-rename с превью и одним undo. https://getcmdr.com/features
14. ripgrep FAQ — SIMD/литеральные оптимизации, параллельный обход, `.gitignore`, NUL = бинарник. https://ripgrep.dev/docs/faq
15. *Inside ripgrep: The Crate Architecture* — `WalkParallel`, `Ignore`-цепочка, 64 КиБ `LineBuffer`, `Searcher`. https://pyshine.com/ripgrep
16. inotify(7) — не рекурсивен, `IN_Q_OVERFLOW`, гонки `IN_MOVED_FROM/TO`, псевдо-ФС не наблюдаемы. https://man7.org/linux/man-pages/man7/inotify.7.html
17. LWN, *Filesystem notification, part 2* — практика кэша каталогов на inotify, порядок добавления watch, восстановление после overflow. https://lwn.net/Articles/605128/
18. Nerd Fonts FAQ — double-width/ambiguous глифы, `Nerd Font Mono`. https://github.com/ryanoasis/nerd-fonts/wiki/FAQ-and-Troubleshooting
19. PowerRename — превью результата до применения, undo пакета. https://learn.microsoft.com/en-us/windows/powertoys/powerrename
20. Blood 0.0.23, локальная документация: `blood guide ui`, `blood guide concurrency`, `blood guide packages`, `blood map --sig` (`std.os.DirFd`, `std.os.DirCursor`, `std.os.copy_file_range_all`, `std.os.statx_in`, `std.sys.Stat`, `std.sys.DirEntry`, `std.hash.Xxh64`, `std.compress`, `pkg/zip`, `pkg/tar`, `pkg/cache`, `pkg/regex`, `pkg/fuzzy`, `pkg/syntax`, `pkg/image`, `pkg/watch`, `pkg/verify`).
