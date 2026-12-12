.pragma library

// Minimal pure-JS SHA-256 + salted hex hashing for Omarchy Touch Lock (Pattern & PIN).
// Zero external dependencies; instant synchronous verification in QML.

function _rotr(x, n) {
  return (x >>> n) | (x << (32 - n))
}

var _K = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
]

function sha256(str) {
  var bytes = []
  for (var i = 0; i < str.length; i++) {
    var c = str.charCodeAt(i)
    if (c < 0x80) bytes.push(c)
    else if (c < 0x800) { bytes.push(0xc0 | (c >> 6)); bytes.push(0x80 | (c & 0x3f)) }
    else { bytes.push(0xe0 | (c >> 12)); bytes.push(0x80 | ((c >> 6) & 0x3f)); bytes.push(0x80 | (c & 0x3f)) }
  }
  var bitLen = bytes.length * 8
  bytes.push(0x80)
  while ((bytes.length % 64) !== 56) bytes.push(0)
  var hi = Math.floor(bitLen / 0x100000000)
  var lo = bitLen >>> 0
  bytes.push((hi >>> 24) & 0xff, (hi >>> 16) & 0xff, (hi >>> 8) & 0xff, hi & 0xff)
  bytes.push((lo >>> 24) & 0xff, (lo >>> 16) & 0xff, (lo >>> 8) & 0xff, lo & 0xff)

  var H = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
  var W = new Array(64)

  for (var off = 0; off < bytes.length; off += 64) {
    for (var t = 0; t < 16; t++) {
      var idx = off + t * 4
      W[t] = ((bytes[idx] << 24) | (bytes[idx + 1] << 16) | (bytes[idx + 2] << 8) | bytes[idx + 3]) >>> 0
    }
    for (var t2 = 16; t2 < 64; t2++) {
      var s0 = (_rotr(W[t2 - 15], 7) ^ _rotr(W[t2 - 15], 18) ^ (W[t2 - 15] >>> 3)) >>> 0
      var s1 = (_rotr(W[t2 - 2], 17) ^ _rotr(W[t2 - 2], 19) ^ (W[t2 - 2] >>> 10)) >>> 0
      W[t2] = (W[t2 - 16] + s0 + W[t2 - 7] + s1) >>> 0
    }
    var a = H[0], b = H[1], c0 = H[2], d = H[3], e = H[4], f = H[5], g = H[6], h = H[7]
    for (var r = 0; r < 64; r++) {
      var S1 = (_rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25)) >>> 0
      var ch = ((e & f) ^ ((~e) & g)) >>> 0
      var temp1 = (h + S1 + ch + _K[r] + W[r]) >>> 0
      var S0 = (_rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22)) >>> 0
      var maj = ((a & b) ^ (a & c0) ^ (b & c0)) >>> 0
      var temp2 = (S0 + maj) >>> 0
      h = g; g = f; f = e; e = (d + temp1) >>> 0
      d = c0; c0 = b; b = a; a = (temp1 + temp2) >>> 0
    }
    H[0] = (H[0] + a) >>> 0; H[1] = (H[1] + b) >>> 0; H[2] = (H[2] + c0) >>> 0; H[3] = (H[3] + d) >>> 0
    H[4] = (H[4] + e) >>> 0; H[5] = (H[5] + f) >>> 0; H[6] = (H[6] + g) >>> 0; H[7] = (H[7] + h) >>> 0
  }

  var hex = ""
  for (var j = 0; j < 8; j++) {
    var v = H[j].toString(16)
    while (v.length < 8) v = "0" + v
    hex += v
  }
  return hex
}

function makeSalt() {
  var s = ""
  for (var i = 0; i < 16; i++) s += Math.floor(Math.random() * 16).toString(16)
  return s + Date.now().toString(16)
}

function hashSecret(salt, secret) {
  return sha256(String(salt) + ":omarchy-touch:" + String(secret))
}

function verifySecret(salt, expectedHash, candidate) {
  if (!salt || !expectedHash || !candidate) return false
  return hashSecret(salt, candidate) === expectedHash
}
