/*
    Most of this file is just procedures to create different kinds of nodes more conveniently.
    At the bottom there are a few other useful procedures. Maybe those should be moved up top.
*/

#scope_module

#import "Basic";
#import "Compiler";
Program_Print :: #import "Program_Print";

#scope_export

make_ident :: (name: string, flags: type_of(Code_Ident.flags) = xx 0) -> *Code_Ident {
    ident := New(Code_Ident);
    ident.name = name;
    ident.flags = flags;
    return ident;
}

make_binary_operator :: (operator_type: Operator_Type, left: *Code_Node, right: *Code_Node, flags: Code_Binary_Operator.Flags = xx 0) -> *Code_Binary_Operator {
    code_operator := New(Code_Binary_Operator);
    code_operator.operator_type = operator_type;
    code_operator.left  = left;
    code_operator.right = right;
    return code_operator;
}

make_unary_operator :: (operator_type: Operator_Type, expression: *Code_Node) -> *Code_Unary_Operator {
    code_operator := New(Code_Unary_Operator);
    code_operator.operator_type = operator_type;
    code_operator.subexpression = expression;
    return code_operator;
}

make_pointer_to :: (subexpression: *Code_Node) -> *Code_Unary_Operator {
    return make_unary_operator(#char "*", subexpression);
}

make_dot_dereference :: (left: *Code_Node, member_name: string) -> *Code_Binary_Operator {
    return make_binary_operator(#char ".", left, make_ident(member_name));
}

make_array_subscript :: (array: *Code_Node, index: int) -> *Code_Binary_Operator {
    return make_binary_operator(.ARRAY_SUBSCRIPT, array, make_integer_literal(index));
}

make_assignment :: (left: *Code_Node, right: *Code_Node) -> *Code_Binary_Operator {
    return make_binary_operator(#char "=", left, right);
}


make_procedure_call :: (procedure_name: string, arguments: ..Code_Argument) -> *Code_Procedure_Call {
    call := New(Code_Procedure_Call);
    call.procedure_expression = make_ident(procedure_name);
    call.arguments_unsorted   = array_copy(arguments);
    return call;
}

make_procedure_call :: (procedure_expression: *Code_Node, arguments: ..Code_Argument) -> *Code_Procedure_Call {
    call := New(Code_Procedure_Call);
    call.procedure_expression = procedure_expression;
    call.arguments_unsorted   = array_copy(arguments);
    return call;
}

make_block :: (statements: ..*Code_Node, info := Code_Block.{ block_type = .IMPERATIVE, node_flags = .IS_PARENTHESIZED }) -> *Code_Block {
    block := New(Code_Block);
    block.* = info;
    block.statements = array_copy(statements);
    return block;
}

make_block :: (
    statements: [] *Code_Node = .[],
    block_type       := Code_Block.block_type.IMPERATIVE, 
    block_flags      := cast(type_of(Code_Block.block_flags)) 0, 
    node_flags       := Code_Node.node_flags.IS_PARENTHESIZED, 
) -> *Code_Block {
    block := New(Code_Block);
    block.block_type  = block_type;
    block.block_flags = block_flags;
    block.node_flags  = node_flags;
    if statements {
        block.statements  = array_copy(statements);
    }
    return block;
}

make_empty_block :: (
    alloc_statements := 0,
    block_type       := Code_Block.block_type.IMPERATIVE, 
    block_flags      := cast(type_of(Code_Block.block_flags)) 0, 
    node_flags       := Code_Node.node_flags.IS_PARENTHESIZED,
) -> *Code_Block {
    block := New(Code_Block);
    block.block_type  = block_type;
    block.block_flags = block_flags;
    block.node_flags  = node_flags;
    if alloc_statements {
        block.statements = NewArray(alloc_statements, *Code_Node);
    }
    return block;
}


make_compound_declaration :: (
    arguments:      [] Code_Comma_Separated_Argument, 
    operator_type:  Operator_Type                       = 0,
    type_inst:      *Code_Type_Instantiation            = null, 
    expression:     *Code_Node                          = null, 
    flags:          type_of(Code_Declaration.flags)     = 0,
) -> *Code_Compound_Declaration {
    decl := New(Code_Compound_Declaration);
    decl.comma_separated_assignment = New(Code_Comma_Separated_Arguments);
    decl.comma_separated_assignment.arguments = array_copy(arguments);
    decl.declaration_properties = make_declaration("", type_inst, expression, flags);
    return decl;
}

make_declaration :: (name: string, type_inst: *Code_Type_Instantiation = null, expression: *Code_Node = null, flags: type_of(Code_Declaration.flags) = xx 0) -> *Code_Declaration {
    declaration := New(Code_Declaration);
    declaration.name        = name;
    declaration.type_inst   = type_inst;
    declaration.expression  = expression;
    declaration.flags       = flags;
    return declaration;
}

make_declaration :: (name: string, type_name: string, expression: *Code_Node = null, flags: type_of(Code_Declaration.flags) = xx 0) -> *Code_Declaration {
    return make_declaration(name, make_type_inst_from_ident(type_name), expression, flags);
}

make_declaration_from_code :: (name: string, type_inst := #code,null, expression := #code,null, flags: type_of(Code_Declaration.flags) = xx 0) -> *Code_Declaration {
    declaration := New(Code_Declaration);
    declaration.name        = name;
    declaration.type_inst   = ifx type_inst then make_type_inst_from_code(type_inst);
    declaration.expression  = ifx expression then compiler_get_nodes(expression);
    declaration.flags       = flags;
    return declaration;
}

make_constant_declaration :: (name: string, expression: *Code_Node = null, flags: type_of(Code_Declaration.flags) = xx 0) -> *Code_Declaration {
    return make_declaration(name, expression = expression, flags | .IS_CONSTANT);
}

make_type_inst_from_code :: (type_valued_expression: Code) -> *Code_Type_Instantiation {
    type_inst := New(Code_Type_Instantiation);
    type_inst.type_valued_expression = compiler_get_nodes(type_valued_expression);
    return type_inst;
}

make_type_inst :: (type_valued_expression: *Code_Node, flags: type_of(Code_Type_Instantiation.inst_flags) = 0) -> *Code_Type_Instantiation {
    type_inst := New(Code_Type_Instantiation);
    type_inst.type_valued_expression = type_valued_expression;
    return type_inst;
}

make_type_inst_from_ident :: (type_name: string) -> *Code_Type_Instantiation {
    type_inst := New(Code_Type_Instantiation);
    type_inst.type_valued_expression = make_ident(type_name);
    return type_inst;
}

make_type_inst_fixed_array :: (array_element_type: *Code_Type_Instantiation, array_dimension: int) -> *Code_Type_Instantiation {
    type_inst := New(Code_Type_Instantiation);
    type_inst.array_element_type = array_element_type;
    type_inst.array_dimension = array_dimension;
    return type_inst;
}

make_type_inst_array_view :: (array_element_type: *Code_Type_Instantiation) -> *Code_Type_Instantiation {
    type_inst := New(Code_Type_Instantiation);
    type_inst.array_element_type = array_element_type;
    type_inst.inst_flags = .ARRAY_VIEW;
    return type_inst;
}

make_type_inst_resizable_array :: (array_element_type: *Code_Type_Instantiation) -> *Code_Type_Instantiation {
    type_inst := New(Code_Type_Instantiation);
    type_inst.array_element_type = array_element_type;
    type_inst.inst_flags = .RESIZABLE;
    return type_inst;
}

make_type_inst_pointer_to :: (pointer_to: *Code_Type_Instantiation) -> *Code_Type_Instantiation {
    type_inst := New(Code_Type_Instantiation);
    type_inst.pointer_to = pointer_to;
    return type_inst;
}


make_type_inst_from_procedure_header :: (procedure_header: *Code_Procedure_Header, flags: type_of(Code_Type_Instantiation.inst_flags) = 0) -> *Code_Type_Instantiation {
    assert(procedure_header.procedure_flags & .TYPE_ONLY == .TYPE_ONLY, "Procedure header passed to make_type_inst_from_procedure_header must be flagged as TYPE_ONLY.");
    
    type_inst_inner := New(Code_Type_Instantiation);
    type_inst_inner.type_valued_expression = procedure_header;
    type_inst_inner.inst_flags = .TYPE_OF_PROCEDURE;
    
    type_inst := New(Code_Type_Instantiation);
    type_inst.type_directive_target = type_inst_inner;
    type_inst.inst_flags = .TYPE_DIRECTIVE;
    return type_inst;
}


make_cast :: (target_type: *Code_Type_Instantiation, expression: *Code_Node) -> *Code_Cast {
    code_cast := New(Code_Cast);
    code_cast.expression  = expression;
    if target_type {
        code_cast.target_type = target_type;
    } else {
        code_cast.cast_flags |= .IS_AUTO;
    }
    return code_cast;
}

make_ifx_1 :: (then_block: *Code_Block, flags: type_of(Code_If.if_flags) = 0) -> *Code_If {
    code := New(Code_If);
    code.condition  = make_integer_literal(1);
    code.then_block = then_block;
    code.if_flags   = flags | .IS_IFX;
    return code;
}

make_if :: (condition: *Code_Node, then_block: *Code_Block, else_block: *Code_Block, flags: type_of(Code_If.if_flags)) -> *Code_If {
    code := New(Code_If);
    code.condition  = condition;
    code.then_block = then_block;
    code.else_block = else_block;
    code.if_flags   = flags;
    return code;
}

make_if_case :: (condition: *Code_Node, cases: [] *Code_Case) -> *Code_If {
    code_if := New(Code_If);
    code_if.if_flags = .IS_SWITCH_STATEMENT;
    code_if.condition = condition;
    code_if.then_block = ifx 1 {
        block := New(Code_Block);
        block.block_type       = .IMPERATIVE;
        block.owning_statement = code_if;
        block.statements       = cast,force([]*Code_Node) cases;
        block.node_flags |= .IS_PARENTHESIZED;
        for cases {
            // NOTE: I have no idea why, but it seems to be the case that the then blocks of case statements point to the first statement of the then block as their owning statement.
            // it.then_block.owning_statement = it.then_block.statements[0];
            it.then_block.parent = block;
        }
        block;
    };
    return code_if;
}

make_array_literal :: (element_type: *Code_Type_Instantiation, array_members: [] *Code_Node) -> *Code_Literal {
    literal := New(Code_Literal);
    literal.value_type = .ARRAY;
    literal.array_literal_info = New(Code_Array_Literal_Info);
    if element_type {
        literal.array_literal_info.element_type  = element_type;
    } else {
        literal.array_literal_info.array_literal_flags |= .WAS_UNTYPED;
    }
    literal.array_literal_info.array_members = array_members;
    return literal;
}

make_type_of :: (expression: *Code_Node) -> *Code_Expression_Query {
    code_expression_query := New(Code_Expression_Query);
    code_expression_query.query_kind = .TYPE_OF;
    code_expression_query.expression_to_query = expression;
    return code_expression_query;
}

make_float32_literal :: (v: float32) -> *Code_Literal {
    literal := New(Code_Literal);
    literal.value_type    = .NUMBER;
    literal.value_flags   = .IS_A_NUMBER | .FLOAT;
    literal._float64      = v;
    return literal;
}

make_float64_literal :: (v: float64) -> *Code_Literal {
    literal := New(Code_Literal);
    literal.value_type    = .NUMBER;
    literal.value_flags   = .IS_A_NUMBER | .FLOAT | .DEFAULTS_TO_FLOAT64;
    literal._float64      = v;
    return literal;
}

make_return :: (return_values: ..Code_Argument, flags := cast(Code_Return.Flags) 0) -> *Code_Return {
    return_statement := New(Code_Return);
    return_statement.return_flags = flags;
    if return_values {
        return_statement.arguments_unsorted = return_values;
    }
    return return_statement;
}

make_return :: (return_values: ..*Code_Node, flags := cast(Code_Return.Flags) 0) -> *Code_Return {
    return_statement := New(Code_Return);
    return_statement.return_flags = flags;
    if return_values {
        return_statement.arguments_unsorted = NewArray(return_values.count, Code_Argument);
        for *argument, index: return_statement.arguments_unsorted {
            argument.* = .{ expression = return_values[index] };
        }
    }
    return return_statement;
}

make_directive_code :: (expression: *Code_Node) -> *Code_Directive_Code {
    code := New(Code_Directive_Code);
    code.expression = expression;
    return code;
}

make_directive_insert :: (
    expression:           *Code_Node,
    scope_redirection:    *Code_Node = null,
    break_replacement:    *Code_Node = null,
    continue_replacement: *Code_Node = null,
    remove_replacement:   *Code_Node = null,
) -> *Code_Directive_Insert {
    insert := New(Code_Directive_Insert);
    if expression.kind == {
      case .LITERAL;
        literal := expression.(*Code_Literal);
        if literal.value_type == .STRING {
            insert.expression = literal;
        } else {
            insert.expression = make_directive_code(literal);
        }
      case;
        insert.expression = make_directive_code(expression);
    }
    insert.scope_redirection    = scope_redirection;
    insert.break_replacement    = break_replacement;
    insert.continue_replacement = continue_replacement;
    insert.remove_replacement   = remove_replacement;
    return insert;
}

make_procedure_header :: (info: Code_Procedure_Header, body: *Code_Procedure_Body = null, block: *Code_Block = null) -> *Code_Procedure_Header {
    header := New(Code_Procedure_Header);
    header.* = info;
    
    // strip any weird flags that user may have set incorrectly or copied accidentally
    // header.procedure_flags &= ~(.TYPE_ONLY);
    
    if block != null {
        // If a body block was given, but no body, then we need to allocate a body to connect the header and block.
        if body == null {
            body = New(Code_Procedure_Body);
        }
        body.block  = block;
    }
    
    if body != null {
        header.body_or_null = body;
        body.header = header;
    }
    
    return header;
}

link_struct_body :: (code_struct: *Code_Struct, body: *Code_Block) {
    body.belongs_to_struct = code_struct;
    code_struct.block = body;
}

get_location :: (code: *Code_Node) -> Source_Code_Location {
    return ifx code then Source_Code_Location.{
        fully_pathed_filename = ifx code.enclosing_load then code.enclosing_load.fully_pathed_filename,
        line_number = code.l0,
        character_number = code.c0,
    };
}

print_code :: (code: *Code_Node) {
    push_allocator(temp);
    builder: String_Builder;
    Program_Print.print_expression(*builder, code);
    append(*builder, "\n");
    write_string(builder_to_string(*builder));
}

sprint_code :: (root: *Code_Node) -> string {
    push_allocator(temp);
    debug_builder: String_Builder;
    Program_Print.print_expression(*debug_builder, root);
    return builder_to_string(*debug_builder);
}
