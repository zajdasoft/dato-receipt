//! The session's recording for diagnostics: every exchange as
//! `scanner_escl2::RecordingTransport` writes it, with the image bytes left
//! out (they show the receipt, and they are most of the size).

use std::io::Write;
use std::sync::{Arc, Mutex, PoisonError};

const IMAGE_REQUEST_PREFIX: &str = "494d4720";
const EMPTY: &str = "-";

/// A recording sink the session writes to while the app may read it.
#[derive(Debug, Clone, Default)]
pub(crate) struct SharedRecording {
  bytes: Arc<Mutex<Vec<u8>>>,
}

impl SharedRecording {
  /// The recording so far, with image data left out.
  pub(crate) fn text_without_images(&self) -> String {
    let bytes = self.bytes.lock().unwrap_or_else(PoisonError::into_inner);
    leave_out_images(&String::from_utf8_lossy(&bytes))
  }
}

impl Write for SharedRecording {
  fn write(&mut self, buffer: &[u8]) -> std::io::Result<usize> {
    let mut bytes = self.bytes.lock().unwrap_or_else(PoisonError::into_inner);
    bytes.extend_from_slice(buffer);
    Ok(buffer.len())
  }

  fn flush(&mut self) -> std::io::Result<()> {
    Ok(())
  }
}

/// Replaces the reply of every data read that follows an `IMG ` request with
/// a note of how many bytes were left out.
pub fn leave_out_images(recording: &str) -> String {
  let mut result = String::with_capacity(recording.len().min(1 << 20));
  let mut after_image_request = false;
  let mut image_reply_next = false;
  for line in recording.lines() {
    if let Some(request) = line.strip_prefix("> ") {
      let request = request.split(' ').next().unwrap_or_default();
      image_reply_next = after_image_request && request == EMPTY;
      after_image_request = request.starts_with(IMAGE_REQUEST_PREFIX);
      result.push_str(line);
    } else if let (true, Some(reply)) = (image_reply_next, line.strip_prefix("< ")) {
      image_reply_next = false;
      let length = if reply == EMPTY { 0 } else { reply.len() / 2 };
      result.push_str(&format!("< ({length} image bytes left out)"));
    } else {
      result.push_str(line);
    }
    result.push('\n');
  }
  result
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn only_the_data_read_after_an_image_request_is_left_out() {
    let recording = "\
> 494e464f7830303030303030 64
< 494e464f
> - 4
< 23505244
> 494d47207830303030303030 64
< 494d4720
> - 3
< ffd8ff
";

    let text = leave_out_images(recording);

    assert_eq!(
      text,
      "\
> 494e464f7830303030303030 64
< 494e464f
> - 4
< 23505244
> 494d47207830303030303030 64
< 494d4720
> - 3
< (3 image bytes left out)
"
    );
  }

  #[test]
  fn the_shared_recording_collects_what_is_written() {
    let recording = SharedRecording::default();
    let mut writer = recording.clone();

    writeln!(writer, "> 1c58 1").unwrap_or_default();
    writeln!(writer, "< 06").unwrap_or_default();

    assert_eq!(recording.text_without_images(), "> 1c58 1\n< 06\n");
  }
}
