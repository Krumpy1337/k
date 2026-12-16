use std::collections::BTreeMap;

use super::types::{ir_type, IrType, StructFieldLayout, StructLayout};
use crate::parser::Program;

pub fn ir_alignment(ty: &IrType, structs: &BTreeMap<String, StructLayout>) -> i64 {
    match ty {
        IrType::Char | IrType::U8 | IrType::Bool => 1,
        IrType::U16 => 2,
        IrType::U32 | IrType::I32 => 4,
        IrType::U64 | IrType::I64 | IrType::Int | IrType::Pointer(_, _) | IrType::Void => 8,
        IrType::Struct(name) => structs.get(name).map(|s| s.align).unwrap_or(8),
    }
}

pub fn ir_size(ty: &IrType, structs: &BTreeMap<String, StructLayout>) -> i64 {
    match ty {
        IrType::Char | IrType::U8 | IrType::Bool => 1,
        IrType::U16 => 2,
        IrType::U32 | IrType::I32 => 4,
        IrType::U64 | IrType::I64 | IrType::Int | IrType::Pointer(_, _) | IrType::Void => 8,
        IrType::Struct(name) => structs.get(name).map(|s| s.size).unwrap_or(8),
    }
}

pub(super) fn build_struct_layouts(program: &Program) -> BTreeMap<String, StructLayout> {
    let mut layouts = BTreeMap::new();
    for definition in &program.structs {
        let mut offset = 0i64;
        let mut max_align = 1i64;
        let mut fields = BTreeMap::new();
        for field in &definition.fields {
            let ty = ir_type(&field.ty);
            let field_align = ir_alignment(&ty, &layouts);
            let field_size = ir_size(&ty, &layouts);
            if field_align > max_align {
                max_align = field_align;
            }
            offset = align_up(offset, field_align);
            let layout = StructFieldLayout { offset, ty };
            offset += field_size;
            fields.insert(field.name.clone(), layout);
        }
        layouts.insert(
            definition.name.clone(),
            StructLayout {
                size: align_up(offset, max_align),
                align: max_align,
                fields,
            },
        );
    }
    layouts
}

fn align_up(offset: i64, align: i64) -> i64 {
    if offset % align == 0 {
        offset
    } else {
        offset + align - (offset % align)
    }
}
