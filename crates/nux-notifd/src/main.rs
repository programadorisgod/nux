use serde::Serialize;
use std::env;
use std::io::{BufRead, BufReader};
use std::process::{Command, Stdio};
use std::sync::mpsc::{self, SyncSender};
use std::thread;

const SERVICE_TARGET: &str = "programadorisgod/nux:nux-service";

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct NotifEvent {
    pub app: String,
    pub replaces_id: u32,
    pub summary: String,
    pub body: String,
    pub urgency: u8,
    pub timeout_ms: i32,
}

#[derive(Default)]
struct Parser {
    in_notify: bool,
    field_idx: usize,
    in_array_depth: usize,
    in_string: bool,
    string_buf: String,
    saw_urgency_key: bool,
    app: String,
    replaces_id: u32,
    summary: String,
    body: String,
    urgency: u8,
    timeout_ms: i32,
}

fn unescape_dbus_str(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars();
    while let Some(c) = chars.next() {
        if c == '\\' {
            match chars.next() {
                Some('n') => out.push(' '),
                Some('r') => {}
                Some('t') => out.push(' '),
                Some('"') => out.push('"'),
                Some('\\') => out.push('\\'),
                Some(other) => {
                    out.push('\\');
                    out.push(other);
                }
                None => out.push('\\'),
            }
        } else if c == '\n' || c == '\r' || c == '\t' {
            out.push(' ');
        } else {
            out.push(c);
        }
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn find_closing_quote(s: &str) -> Option<usize> {
    let bytes = s.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'\\' {
            i += 2;
            continue;
        }
        if bytes[i] == b'"' {
            return Some(i);
        }
        i += 1;
    }
    None
}

impl Parser {
    fn reset_msg(&mut self) {
        self.in_notify = false;
        self.field_idx = 0;
        self.in_array_depth = 0;
        self.in_string = false;
        self.string_buf.clear();
        self.saw_urgency_key = false;
        self.app.clear();
        self.replaces_id = 0;
        self.summary.clear();
        self.body.clear();
        self.urgency = 1; // normal by default
        self.timeout_ms = -1;
    }

    fn finish_string(&mut self, value: String) {
        if self.in_array_depth == 0 {
            match self.field_idx {
                0 => {
                    self.app = value;
                    self.field_idx = 1;
                }
                2 => {
                    // app_icon ignored
                    self.field_idx = 3;
                }
                3 => {
                    self.summary = value;
                    self.field_idx = 4;
                }
                4 => {
                    self.body = value;
                    self.field_idx = 5;
                }
                _ => {}
            }
        } else if self.field_idx == 6 && value == "urgency" {
            self.saw_urgency_key = true;
        }
    }

    fn build_event(&mut self) -> Option<NotifEvent> {
        let ev = NotifEvent {
            app: self.app.clone(),
            replaces_id: self.replaces_id,
            summary: self.summary.clone(),
            body: self.body.clone(),
            urgency: self.urgency,
            timeout_ms: self.timeout_ms,
        };
        self.reset_msg();
        if should_skip(&ev) {
            None
        } else {
            Some(ev)
        }
    }

    fn feed_line(&mut self, line: &str) -> Option<NotifEvent> {
        if self.in_string {
            if let Some(end) = find_closing_quote(line) {
                self.string_buf.push('\n');
                self.string_buf.push_str(&line[..end]);
                let raw = std::mem::take(&mut self.string_buf);
                self.in_string = false;
                self.finish_string(unescape_dbus_str(&raw));
            } else {
                self.string_buf.push('\n');
                self.string_buf.push_str(line);
            }
            return None;
        }

        let t = line.trim();
        if t.starts_with("method call ") {
            let prev = if self.in_notify {
                self.build_event()
            } else {
                self.reset_msg();
                None
            };
            if t.contains("interface=org.freedesktop.Notifications") && t.contains("member=Notify") {
                self.in_notify = true;
            }
            return prev;
        }

        if !self.in_notify {
            return None;
        }

        if t.starts_with("signal ") || t.starts_with("method return ") || t.starts_with("error ") {
            return self.build_event();
        }

        if t.starts_with("array [") {
            if t.ends_with(']') {
                // empty single-line array like `array []`
                if self.in_array_depth == 0 && (self.field_idx == 5 || self.field_idx == 6) {
                    self.field_idx += 1;
                }
            } else {
                self.in_array_depth += 1;
            }
            return None;
        }

        if t == "]" {
            if self.in_array_depth > 0 {
                self.in_array_depth -= 1;
                if self.in_array_depth == 0 && (self.field_idx == 5 || self.field_idx == 6) {
                    self.field_idx += 1;
                }
            }
            return None;
        }

        if let Some(rest) = t.strip_prefix("string \"") {
            if let Some(end) = find_closing_quote(rest) {
                self.finish_string(unescape_dbus_str(&rest[..end]));
            } else {
                self.in_string = true;
                self.string_buf.clear();
                self.string_buf.push_str(rest);
            }
            return None;
        }

        if self.in_array_depth == 0 && self.field_idx == 1 {
            if let Some(rest) = t.strip_prefix("uint32 ") {
                if let Ok(v) = rest.trim().parse::<u32>() {
                    self.replaces_id = v;
                    self.field_idx = 2;
                }
                return None;
            }
        }

        if self.saw_urgency_key && t.contains("byte ") {
            if let Some(pos) = t.rfind("byte ") {
                if let Ok(b) = t[pos + 5..].trim().parse::<u8>() {
                    self.urgency = b.min(2);
                }
            }
            self.saw_urgency_key = false;
            return None;
        }

        if self.in_array_depth == 0 && self.field_idx >= 7 {
            if let Some(rest) = t.strip_prefix("int32 ") {
                if let Ok(v) = rest.trim().parse::<i32>() {
                    self.timeout_ms = v;
                    return self.build_event();
                }
            }
        }

        None
    }
}

pub fn should_skip_with_ignore(ev: &NotifEvent, extra_ignore: &[String]) -> bool {
    if ev.summary.is_empty() && ev.body.is_empty() {
        return true;
    }
    let app_lc = ev.app.to_ascii_lowercase();
    if app_lc == "nux" || app_lc == "nux-internal" {
        return true;
    }
    // Avoid duplicating internal noctalia.notify("Nux", ...) calls
    if app_lc == "noctalia" && ev.summary.eq_ignore_ascii_case("nux") {
        return true;
    }
    if extra_ignore.iter().any(|ig| ig == &app_lc) {
        return true;
    }
    false
}

pub fn should_skip(ev: &NotifEvent) -> bool {
    should_skip_with_ignore(ev, &[])
}

fn parse_ignore_env() -> Vec<String> {
    env::var("NUX_NOTIF_IGNORE")
        .unwrap_or_default()
        .split(',')
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty())
        .collect()
}

fn dispatch_event(ev: &NotifEvent, dry_run: bool, tx: Option<&SyncSender<String>>) {
    let Ok(json) = serde_json::to_string(ev) else {
        return;
    };
    if dry_run {
        println!("{json}");
        return;
    }
    if let Some(sender) = tx {
        // Non-blocking enqueue: never stall D-Bus monitoring if noctalia is busy/reloading
        let _ = sender.try_send(json);
    }
}

fn main() {
    let args: Vec<String> = env::args().collect();
    let dry_run = args.iter().any(|a| a == "--dry-run");
    let parse_stdin = args.iter().any(|a| a == "--parse-stdin");
    let extra_ignore = parse_ignore_env();

    // Dedicated worker thread reaps every `noctalia msg` child (0 zombies, non-blocking reader)
    let tx = if dry_run {
        None
    } else {
        let (sender, receiver) = mpsc::sync_channel::<String>(16);
        thread::spawn(move || {
            for json in receiver {
                let _ = Command::new("noctalia")
                    .args(["msg", "plugin", SERVICE_TARGET, "all", "sys-notif", &json])
                    .stdout(Stdio::null())
                    .stderr(Stdio::null())
                    .status();
            }
        });
        Some(sender)
    };

    let mut parser = Parser::default();

    if parse_stdin {
        let stdin = std::io::stdin();
        for line in stdin.lock().lines().map_while(Result::ok) {
            if let Some(ev) = parser.feed_line(&line) {
                if !should_skip_with_ignore(&ev, &extra_ignore) {
                    dispatch_event(&ev, dry_run, tx.as_ref());
                }
            }
        }
        return;
    }

    let mut child = Command::new("dbus-monitor")
        .args([
            "--session",
            "--monitor",
            "type='method_call',interface='org.freedesktop.Notifications',member='Notify'",
        ])
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .expect("failed to spawn dbus-monitor");

    let stdout = child.stdout.take().expect("missing dbus-monitor stdout");
    let reader = BufReader::new(stdout);
    for line in reader.lines().map_while(Result::ok) {
        if let Some(ev) = parser.feed_line(&line) {
            if !should_skip_with_ignore(&ev, &extra_ignore) {
                dispatch_event(&ev, dry_run, tx.as_ref());
            }
        }
    }
    let _ = child.wait();
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse_all(input: &str) -> Vec<NotifEvent> {
        let mut p = Parser::default();
        let mut out = Vec::new();
        for line in input.lines() {
            if let Some(ev) = p.feed_line(line) {
                out.push(ev);
            }
        }
        out
    }

    #[test]
    fn parses_normal_single_line() {
        let sample = r#"method call time=1.0 sender=:1.2 -> destination=:1.3 serial=9 path=/org/freedesktop/Notifications; interface=org.freedesktop.Notifications; member=Notify
   string "Discord"
   uint32 0
   string "discord"
   string "Nuevo mensaje"
   string "Hola desde Wayland"
   array [
   ]
   array [
      dict entry(
         string "urgency"
         variant             byte 1
      )
   ]
   int32 5000"#;
        let evs = parse_all(sample);
        assert_eq!(evs.len(), 1);
        assert_eq!(evs[0].app, "Discord");
        assert_eq!(evs[0].summary, "Nuevo mensaje");
        assert_eq!(evs[0].body, "Hola desde Wayland");
        assert_eq!(evs[0].urgency, 1);
        assert_eq!(evs[0].timeout_ms, 5000);
    }

    #[test]
    fn parses_multiline_body_and_critical_urgency() {
        let sample = "method call time=1.0 sender=:1.2 -> destination=:1.3 serial=9 path=/org/freedesktop/Notifications; interface=org.freedesktop.Notifications; member=Notify\n\
   string \"TestApp\"\n\
   uint32 42\n\
   string \"\"\n\
   string \"Alerta crítica\"\n\
   string \"Linea 1\nLinea 2 con \\\"comillas\\\"\"\n\
   array [\n\
   ]\n\
   array [\n\
      dict entry(\n\
         string \"urgency\"\n\
         variant             byte 2\n\
      )\n\
   ]\n\
   int32 -1";
        let evs = parse_all(sample);
        assert_eq!(evs.len(), 1);
        assert_eq!(evs[0].replaces_id, 42);
        assert_eq!(evs[0].urgency, 2);
        assert_eq!(evs[0].body, "Linea 1 Linea 2 con \"comillas\"");
        assert_eq!(evs[0].timeout_ms, -1);
    }

    #[test]
    fn parses_low_urgency_and_empty_hints() {
        let sample = r#"method call time=1.0 sender=:1.2 -> destination=:1.3 serial=9 path=/org/freedesktop/Notifications; interface=org.freedesktop.Notifications; member=Notify
   string "Mail"
   uint32 0
   string ""
   string "Sin urgente"
   string ""
   array []
   array []
   int32 0"#;
        let evs = parse_all(sample);
        assert_eq!(evs.len(), 1);
        assert_eq!(evs[0].app, "Mail");
        assert_eq!(evs[0].urgency, 1);
        assert_eq!(evs[0].timeout_ms, 0);
    }

    #[test]
    fn skips_nux_self_notifications() {
        let sample = r#"method call time=1.0 sender=:1.2 -> destination=:1.3 serial=9 path=/org/freedesktop/Notifications; interface=org.freedesktop.Notifications; member=Notify
   string "Noctalia"
   uint32 0
   string ""
   string "Nux"
   string "Nota copiada"
   array [
   ]
   array [
   ]
   int32 -1"#;
        let evs = parse_all(sample);
        assert!(evs.is_empty());

        let ev2 = NotifEvent {
            app: "Nux".into(),
            replaces_id: 0,
            summary: "Agua".into(),
            body: "Bebe".into(),
            urgency: 1,
            timeout_ms: 5000,
        };
        assert!(should_skip(&ev2));
    }

    #[test]
    fn skips_empty_notification() {
        let ev = NotifEvent {
            app: "Foo".into(),
            replaces_id: 0,
            summary: "".into(),
            body: "".into(),
            urgency: 0,
            timeout_ms: 0,
        };
        assert!(should_skip(&ev));
    }

    #[test]
    fn honors_extra_ignore_list() {
        let ev = NotifEvent {
            app: "Spotify".into(),
            replaces_id: 0,
            summary: "Track".into(),
            body: "Playing".into(),
            urgency: 1,
            timeout_ms: 3000,
        };
        assert!(!should_skip_with_ignore(&ev, &["discord".into()]));
        assert!(should_skip_with_ignore(&ev, &["spotify".into(), "discord".into()]));
    }
}
