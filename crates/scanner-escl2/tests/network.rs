use std::cell::RefCell;
use std::io::{Cursor, Read, Write};
use std::rc::Rc;

use scanner_escl2::{NetworkTransport, Transport, TransportError};

struct MemoryStream {
  incoming: Cursor<Vec<u8>>,
  outgoing: Rc<RefCell<Vec<u8>>>,
}

impl Read for MemoryStream {
  fn read(&mut self, buffer: &mut [u8]) -> std::io::Result<usize> {
    self.incoming.read(buffer)
  }
}

impl Write for MemoryStream {
  fn write(&mut self, buffer: &[u8]) -> std::io::Result<usize> {
    self.outgoing.borrow_mut().extend_from_slice(buffer);
    Ok(buffer.len())
  }

  fn flush(&mut self) -> std::io::Result<()> {
    Ok(())
  }
}

fn frame(kind: [u8; 2], payload: &[u8]) -> Vec<u8> {
  let mut bytes = vec![b'I', b'S', kind[0], kind[1], 0x00, 0x0C];
  bytes.extend_from_slice(&u32::try_from(payload.len()).expect("small").to_be_bytes());
  bytes.extend_from_slice(&[0, 0]);
  bytes.extend_from_slice(payload);
  bytes
}

fn stream(incoming: Vec<u8>) -> (MemoryStream, Rc<RefCell<Vec<u8>>>) {
  let outgoing = Rc::new(RefCell::new(Vec::new()));
  (
    MemoryStream {
      incoming: Cursor::new(incoming),
      outgoing: Rc::clone(&outgoing),
    },
    outgoing,
  )
}

const LOCK_FRAME: [u8; 19] = [
  b'I', b'S', 0x21, 0x00, 0x00, 0x0C, 0, 0, 0, 7, 0, 0, 0x01, 0xA0, 0x04, 0x00, 0x00, 0x01, 0x2C,
];
const UNLOCK_FRAME: [u8; 12] = [b'I', b'S', 0x21, 0x01, 0x00, 0x0C, 0, 0, 0, 0, 0, 0];

#[test]
fn opening_reads_the_welcome_and_locks_the_scanner() {
  let mut incoming = frame([0x80, 0x00], &[0, 0, 0, 0, 0]);
  incoming.extend(frame([0xA1, 0x00], &[0x06]));
  let (stream, outgoing) = stream(incoming);

  let transport = NetworkTransport::open(stream).expect("scanner accepts the lock");

  assert_eq!(outgoing.borrow().as_slice(), LOCK_FRAME);
  drop(transport);
  assert_eq!(&outgoing.borrow()[LOCK_FRAME.len()..], UNLOCK_FRAME);
}

#[test]
fn an_exchange_is_framed_with_the_payload_and_the_expected_reply_size() {
  let reply = b"INFOx0000000".to_vec();
  let mut incoming = frame([0x80, 0x00], &[0, 0, 0, 0, 0]);
  incoming.extend(frame([0xA1, 0x00], &[0x06]));
  incoming.extend(frame([0xA0, 0x00], &reply));
  incoming.extend(frame([0xA0, 0x00], b"data"));
  let (stream, outgoing) = stream(incoming);
  let mut transport = NetworkTransport::open(stream).expect("scanner accepts the lock");

  let received = transport
    .exchange(b"INFOx0000000", 12)
    .expect("reply arrives");
  let data = transport.exchange(&[], 4).expect("data arrives");

  assert_eq!(received, reply);
  assert_eq!(data, b"data");
  let mut expected = vec![
    b'I', b'S', 0x20, 0x00, 0x00, 0x0C, 0, 0, 0, 20, 0, 0, 0, 0, 0, 12, 0, 0, 0, 12,
  ];
  expected.extend_from_slice(b"INFOx0000000");
  expected.extend_from_slice(&[
    b'I', b'S', 0x20, 0x00, 0x00, 0x0C, 0, 0, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4,
  ]);
  assert_eq!(&outgoing.borrow()[LOCK_FRAME.len()..], expected.as_slice());
}

#[test]
fn the_empty_answer_to_a_request_without_reply_is_read_so_replies_stay_in_step() {
  let mut incoming = frame([0x80, 0x00], &[0, 0, 0, 0, 0]);
  incoming.extend(frame([0xA1, 0x00], &[0x06]));
  incoming.extend(frame([0xA0, 0x00], &[]));
  incoming.extend(frame([0xA0, 0x00], b"PARAx0000000"));
  let (stream, _) = stream(incoming);
  let mut transport = NetworkTransport::open(stream).expect("scanner accepts the lock");

  let announced = transport
    .exchange(b"PARAx0000004", 0)
    .expect("the empty answer is read");
  let reply = transport
    .exchange(b"#ADF", 12)
    .expect("the reply to the parameters arrives");

  assert!(announced.is_empty());
  assert_eq!(reply, b"PARAx0000000");
}

#[test]
fn a_reply_that_is_not_a_scanner_frame_is_refused() {
  let mut incoming = frame([0x80, 0x00], &[0, 0, 0, 0, 0]);
  incoming.extend(frame([0xA1, 0x00], &[0x06]));
  incoming.extend(b"HTTP/1.1 400 Bad Request\r\n\r\n".to_vec());
  let (stream, _) = stream(incoming);
  let mut transport = NetworkTransport::open(stream).expect("scanner accepts the lock");

  let result = transport.exchange(b"INFOx0000000", 64);

  assert!(
    matches!(result, Err(TransportError::Framing(_))),
    "{result:?}"
  );
}

#[test]
fn a_refused_lock_is_reported() {
  let mut incoming = frame([0x80, 0x00], &[0, 0, 0, 0, 0]);
  incoming.extend(frame([0xA1, 0x00], &[0x15]));
  let (stream, _) = stream(incoming);

  let result = NetworkTransport::open(stream);

  assert!(
    matches!(result, Err(TransportError::Refused)),
    "{:?}",
    result.err()
  );
}
