`cli_event_stream` delivers typed progress events from Blood CLI programs as newline-delimited JSON. It lets a CLI report progress on a separate stream while keeping its normal output available for results.

# What It Does

- **Typed events.** Accepts records that implement `std.Json`, including structs derived with `@derive(std.Json)`.
- **Output routing.** Sends records to standard output, standard error, an inherited descriptor, a Unix socket, or a TCP socket.
- **Shared delivery.** Lets scoped tasks write through one reporter and keeps successful records intact across short writes.
- **Cancellation.** Stops a waiting emitter or a backpressured stream write and returns a typed failure.

# How It Works

1. Parse a destination string and connect a reporter. Use an inactive reporter when progress output is disabled.
2. Borrow the reporter from each task that needs to report progress. Emit typed records as work advances.
3. Join the tasks and close the reporter.

# How it Really Works

- Each emit buffers one JSON record with a trailing LF and writes the entire frame before another task can write to that reporter. A successful emit means the destination accepted the bytes. Disk durability and peer receipt require separate confirmation.
- Once a write fails or is cancelled after sending part of a frame, the reporter refuses further emits. A reader should discard an incomplete final line. Connect a new stream before resuming delivery.
- A reporter duplicates inherited descriptors with close-on-exec and restores their original flags on close. Give the reporter exclusive use of the open file description while it is active, including when selecting `stdout` or `stderr`. Other writers or flag changes can interfere with delivery.
- Socket connection attempts share a ten-second deadline. A system DNS lookup or an in-flight regular-file write can finish after cancellation because the OS call itself is synchronous.

# Prerequisites

- Blood 0.0.26 and Clang 16 or newer on macOS or Linux.

# Installation

In your CLI package, add `ffi: Ffi {}` to `package.blood` so the entry point can provide `std.os.Libc`. Then add the dependency at the current published commit and lock it.

```sh
repo=https://github.com/alexgorbatchev/cli-event-stream-blood.git
rev=$(git ls-remote "$repo" HEAD | cut -f1)
blood pkg add "$repo" --name cli_event_stream --rev "$rev" --caps Net,Scheduler --allow-ffi
blood pkg lock
```

# Quick Start

For a package named `progress_example`, add this as `main.blood`.

```blood
namespace progress_example

@derive(std.Json)
priv struct Progress {
    kind: str
    percent: u64
}

pub fn main()
    fails {
        cli_event_stream.InvalidTarget, cli_event_stream.ConnectTimeout,
        cli_event_stream.InvalidRecord, cli_event_stream.InterruptedStream,
        std.sys.IoError, std.sys.DnsError, std.tasks.Cancelled
    }
{
    provide { std.sys.Host, std.os.Libc, std.tasks.PoolTasks, cli_event_stream.DescriptorSys } {
        let args = std.os.args()
        let target = if args.is_empty() { "stdout" } else { args[0].clone() }
        let cancel = std.tasks.CancelSource.new()
        defer std.tasks.CancelSource.close(move cancel)
        let reporter = cli_event_stream.Reporter.connect(cli_event_stream.Target.parse(target)?, cancel)?
        defer cli_event_stream.Reporter.close(move reporter)?
        reporter.emit(Progress { kind: "download", percent: 25 }, cancel)?
    }
}
```

`blood run -- stdout` writes one line to standard output.

```json
{"kind":"download","percent":25}
```

Run `blood run -- stderr` to send the same record to standard error. To attach a pre-opened file or pipe, pass its descriptor as `fd://3` (substitute the actual descriptor number). To send over IPC, start a listener before passing its Unix path or TCP address.

# Configuration

| Target | Accepted forms |
| :--- | :--- |
| Standard output | `stdout`, `stdout://` |
| Standard error | `stderr`, `stderr://` |
| Inherited descriptor | `fd://3` (non-negative decimal descriptor) |
| Unix stream socket | `unix://relative.sock`, an absolute path, a path beginning `./` or `../`, or a path ending `.sock` |
| TCP stream socket | `tcp://localhost:9000`, `localhost:9000`, `[::1]:9000` |

# Provenance

The target and framing contracts come from the MIT-licensed [Rust `cli-event-stream` crate](https://github.com/alexgorbatchev/fetch-track-cli/tree/dad856657bca9f288822d6cb84b234575cb02bb2/crates/cli-event-stream).

# License

[MIT License](LICENSE) © 2026 Alex Gorbatchev.
