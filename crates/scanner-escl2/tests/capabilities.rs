use scanner_escl2::fake::FakeScanner;
use scanner_escl2::{Alignment, Resolutions, Scanner, Size, TransferFormat};

#[test]
fn reads_the_ds80w_capabilities_from_the_scanner() {
  let mut scanner = Scanner::open(FakeScanner::ds80w()).expect("scanner opens");

  let capabilities = scanner.capabilities().expect("capabilities are read");

  assert_eq!(capabilities.product.as_deref(), Some("DS-80W"));
  let feeder = capabilities.feeder.expect("the DS-80W has a feeder");
  assert_eq!(
    feeder.area,
    Some(Size {
      width: 850,
      height: 1400
    })
  );
  assert_eq!(
    feeder.minimum,
    Some(Size {
      width: 200,
      height: 200
    })
  );
  assert_eq!(
    feeder.maximum,
    Some(Size {
      width: 850,
      height: 7200
    })
  );
  assert_eq!(feeder.alignment, Some(Alignment::Left));
  assert!(feeder.auto_scan);
  assert!(feeder.pre_feed);
  assert_eq!(capabilities.formats, vec![TransferFormat::Jpeg]);
  assert_eq!(
    capabilities
      .jpeg_quality
      .map(|range| (range.minimum, range.maximum)),
    Some((1, 100))
  );
  assert_eq!(
    capabilities.resolutions,
    Some(Resolutions::List(vec![200, 300, 400, 600]))
  );
}

#[test]
fn closing_the_session_tells_the_scanner_it_is_finished() {
  let scanner = Scanner::open(FakeScanner::ds80w()).expect("scanner opens");

  let fake = scanner.close().expect("session closes");

  assert_eq!(fake.commands(), ["FIN "]);
}
