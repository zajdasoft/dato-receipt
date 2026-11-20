//! Shared receipt domain used by every Dato Receipt app.
//!
//! Holds the platform-independent parts: the receipt model, the checks run on
//! extracted data, ISDOC generation, the receipt lifecycle and content
//! fingerprints. The apps (iOS, Android, the scanner box) depend on this crate;
//! it depends on no hardware, network or storage.
