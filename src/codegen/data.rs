use super::Generator;

impl Generator {
    pub(super) fn data_bytes<'a>(&mut self, bytes: impl Iterator<Item = &'a u8>) -> String {
        let label = self.fresh_label("string");
        let listed = bytes.map(u8::to_string).collect::<Vec<_>>().join(", ");
        self.data
            .push_str(&format!("{label}:\n  .byte {listed}\n"));
        label
    }

    pub(super) fn string_literal(&mut self, value: &[u8]) {
        let label = self.data_bytes(value.iter().chain(std::iter::once(&0)));
        self.output
            .push_str(&format!("  lea rax, {label}[rip]\n  push rax\n"));
    }
}
