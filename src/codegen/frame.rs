use std::collections::{BTreeMap, HashMap};

use super::expr::emit_store;
use super::{CodegenError, Generator};
use crate::ir::{IrFunction, IrType};

pub(super) struct Frame {
    slots: HashMap<String, i32>,
    pub(super) labels: Vec<String>,
    pub(super) return_label: String,
}

impl Frame {
    pub(super) fn slot(&self, name: &str) -> Result<i32, CodegenError> {
        self.slots
            .get(name)
            .copied()
            .ok_or_else(|| CodegenError::new("unknown local"))
    }
}

fn slot_size(ty: &IrType, structs: &BTreeMap<String, i64>) -> i32 {
    match ty {
        IrType::Struct(name) => structs.get(name).copied().unwrap_or(8) as i32,
        _ => 8,
    }
}

impl Generator {
    pub(super) fn function(
        &mut self,
        name: &str,
        function: &IrFunction,
    ) -> Result<(), CodegenError> {
        let mut slots = HashMap::new();
        let mut frame_size = 0i32;
        for local in &function.locals {
            frame_size += slot_size(&local.ty, &self.struct_sizes);
            slots.insert(local.name.clone(), frame_size);
        }
        frame_size = (frame_size + 15) & !15;
        if let Some(limit) = self.abi.frame_limit.filter(|&limit| frame_size >= limit) {
            return Err(CodegenError {
                message: format!(
                    "stack frame of {frame_size} bytes in `{name}` exceeds the {} limit of {} bytes",
                    self.target.name(),
                    limit - 1
                ),
            });
        }
        let return_label = self.fresh_label("return");
        self.output.push_str(&self.format.function_label(name));
        self.output.push_str("  push rbp\n  mov rbp, rsp\n");
        if frame_size != 0 {
            self.output.push_str(&format!("  sub rsp, {frame_size}\n"));
        }
        self.spill_parameters(function, &slots)?;
        let labels = function
            .blocks
            .iter()
            .map(|block| match block.id {
                0 => name.to_owned(),
                _ => self.fresh_label("block"),
            })
            .collect();
        let frame = Frame {
            slots,
            labels,
            return_label,
        };
        for block in &function.blocks {
            if block.id != 0 {
                self.output
                    .push_str(&format!("{}:\n", frame.labels[block.id]));
            }
            self.block(block, &frame)?;
        }
        self.output.push_str(&format!(
            "  mov rax, 0\n{}:\n  leave\n  ret\n\n",
            frame.return_label
        ));
        Ok(())
    }

    fn spill_parameters(
        &mut self,
        function: &IrFunction,
        slots: &HashMap<String, i32>,
    ) -> Result<(), CodegenError> {
        for index in 0..function.parameters.len() {
            let local = function
                .locals
                .get(index)
                .ok_or_else(|| CodegenError::new("missing parameter local"))?;
            let source = match self.abi.arg_registers.get(index) {
                Some(register) => (*register).to_owned(),
                None => {
                    let stack_index = (index - self.abi.reg_arg_count()) as i32;
                    format!(
                        "QWORD PTR [rbp+{}]",
                        16 + self.abi.shadow_bytes + 8 * stack_index
                    )
                }
            };
            self.output.push_str(&format!("  mov rax, {source}\n"));
            let address = format!("[rbp-{}]", slots[&local.name]);
            emit_store(&mut self.output, &address, &local.ty);
        }
        Ok(())
    }
}
