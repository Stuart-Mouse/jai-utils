
#import "Basic";
#import "Compiler";
#import "Code_Format";


// The only restriction on closure procedures is that the first parameter needs to be a polymorphic type,
// as this will be used to define the capture struct.
// closure_proc :: (captures: $Captures, ...) -> ... { ... }

// We then need to use code_of in order to get the procedure code, since this is the only way to ensure that we will actually get the procedure body inside of make_closure.
// make_closure(code_of(Closure_Proc), [captures]);




Any_Closure :: struct { data: *void; }

Closure_Data :: struct {
    closure_type_info:  *Type_Info;
    proc:               *void;
    captures:           void; // We allocate the Closure_Data and captures struct together, so the address of this member will be the start of the captures struct.
}

// TODO: I want to be very careful about how we parameterize this struct so that closures with the same underlying procedure type are considered the same closure Type, regardless of the captures.
//       If we want to carry around additional type info about the captures, we should embed that info into the capture struct as a sort of common header, so that its accesible at runtime only if needed. 

Closure :: struct(Base_Procedure_Type: Type) {
    data: *Closure_Metadata;
    
    ARGUMENT_TYPES :: #run -> [] Type {
        proc_info := type_info(Base_Procedure_Type);
        types := NewArray(proc_info.argument_types.count, Type,, temp);
        for proc_info.argument_types {
            types[it_index] = get_type(it);
        }
        return types;
    }
    
    RETURN_TYPES :: #run -> [] Type {
        proc_info := type_info(Base_Procedure_Type);
        types := NewArray(proc_info.return_types.count, Type,, temp);
        for proc_info.return_types {
            types[it_index] = get_type(it);
        }
        return types;
    }
    
    Closure_Type :: #this;
    
    // TODO: generate Generic_Procedure_Type declaration
    
    /*
        We need to generate a thin wrapper proc to handle the actual internal call to the closure
        This is more complicated than I would like it to be, but unfortunately this is what we are working with right now. I may try to simplify in the future.
        
        call :: (closure: Closure_Type, a0: ARGUMENT_TYPES[0], a1: ARGUMENT_TYPES[1], ...) -> r0: RETURN_TYPES[0], r1: RETURN_TYPES[1], ... {
            assert(closure.closure_type_info == type_info(Closure_Type)); // Additional safety check to make sure closure is valid. Should we include this?
            proc := closure.proc.(Generic_Procedure_Type);
            r0, r1, ... := proc(a0, a1, ...);
            return r0, r1, ...;
        }
    */
    #insert -> Code {
        push_allocator(temp);
        auto_release_temp();
        
        proc_info := type_info(Base_Procedure_Type);
        
        proc_header_info: Code_Procedure_Header;
        array_resize(*proc_header_info.arguments, proc_info.argument_types.count);
        array_resize(*proc_header_info.returns,   proc_info.return_types.count);
        
        // TODO: Need to replace first argument type with Closure type. 
        argument_types_array_ident := make_ident("ARGUMENT_TYPES");
        for index: 0..proc_info.argument_types-1 {
            proc_header_info.arguments[index] = make_declaration(
                name        = tprint("a%", index), 
                expression  = make_array_subscript(argument_types_array_ident, index),
            );
        }
        
        return_types_array_ident := make_ident("RETURN_TYPES");
        for index: 0..proc_info.return_types-1 {
            proc_header_info.arguments[index] = make_declaration(
                // name        = tprint("r%", index), 
                expression  = make_array_subscript(return_types_array_ident, index),
            );
        }
        
        return_values_decl := New(Code_Compound_Declaration);
        return_values_decl.comma_separated_assignment = ifx 1 {
            comma_separated := New(Code_Comma_Separated_Arguments);
            comma_separated.arguments = NewArray(proc_info.return_types, Comma_Seperated_Argument);
            for index: 0..proc_info.return_types-1 {
                comma_separated.arguments[index] = { node = make_ident(tprint("r%", index)) };
            }
            comma_separated;
        };
        
        proc_call := ifx 1 {
            arguments := New()
            
            
            proc_expr := make_dot_dereference
            
            make_procedure_call();
        }   
        
        return_values_decl.declaration_properties = make_declaration(proc_call);
        
        
        body_block := make_block([return_values_decl, return_statement]);
        
        // TODO: also generate proc body which needs to include a procedure call and proper code to marshal return values
        proc_header := make_procedure_header(proc_header_info, block = body_block);
        
        
        call_proc_decl := make_constant_declaration("call", proc_header);
        
        return argument_types, compiler_get_code(call_proc_decl);
    };
}

free_closure :: (closure: *Closure) {
    free(closure.data);
    closure.* = {};
}


// NOTE: perhaps we should put the Type info for every captures struct inside the captures struct allocation, so that Closure.call can do a basic typecheck for safety and to make sure the captures struct was not overwritten or whatever. 

main :: () {
    main_local := 5;
    
    closure_proc :: (using captures: *$Captures, parameter: int) -> int {
        return parameter + main_local;
    }
    
    // closure_proc_2 :: (using captures: $Captures_2, parameter: int) -> int {
    //     return parameter + main_local;
    // }
    
    // log("types match: %", type_of(closure_proc) == type_of(closure_proc_2));
    // #run log("type is : %", type_of(closure_proc));
    
    
    my_closure := make_closure(code_of(closure_proc), [ main_local ]);
    
    // result := my_closure(3);
    
    // log("result is %", result);
}


make_closure :: ($procedure: Code, $captures: Code, $loc := #caller_location) -> $R #modify {
    // We do minimal validation here because we will need to do a bunch in the body anyhow.
    // But we do need to at least get the procedure type here and us it to generate the Closure return type.
    // Forunately for us, it seems that the polymorphic type of procedure, which is something like ($, ...) -> (...)
    // will compare equal with other polymorphic procedures using the same form, which means we don't need to use 
    // a double dynamic_specialize in order to create the type-erased version of the procedure type (where the first parameter type is rectified to *void)
    
    status, root_type := get_root_type(procedure);
    if status != .SUCCESS {
        // TODO: This should really be a compiler_report and assert false kind of situation...
        compiler_report("Unable to infer the type of 'procedure' from the given code. Parameter 'procedure' must be the code_of() of a polymorphic procedure whose first parameter is a *$T.", loc);
        return false;
    }
    
    error_message := "Parameter 'procedure' must be the code_of() of a polymorphic procedure whose first parameter is a *$T.";
    
    proc_info := root_type.(*Type_Info_Procedure);
    if proc_info.type != .PROCEDURE 
    || proc_info.argument_types.count < 1 {
        compiler_report(error_message, loc);
        return false;
    }
    
    pointer_type := proc_info.argument_types[0].(*Type_Info_Pointer);
    if pointer_type.type            != .POINTER 
    || pointer_type.pointer_to.type != .POLYMORPHIC_VARIABLE {
        compiler_report(error_message, loc);
        return false;
    }
    
    R = #dynamic_specialize Closure(Base_Procedure_Type = root_type);
    return true;
} #expand {
    #insert,scope(captures) -> Code {
        ok, capture_args := process_capture_literal(captures);
        if !ok  return #code,null;
        
        capture_types_decl := ifx 1 {
            expressions := NewArray(capture_args.count, *Code_Node);
            for arg, index: capture_args {
                expressions[index] = make_type_of(arg.expression);
            }
            array_literal := make_array_literal(make_type_inst_from_ident("Type"), expressions);
            make_constant_declaration("CAPTURE_TYPES",  array_literal);
        };
        
        captures_struct_decl := ifx 1 { 
            block := make_empty_block(capture_args.count);
            
            for arg, index: capture_args {
                type_index  := make_binary_operator(.ARRAY_SUBSCRIPT, make_ident("CAPTURE_TYPES"), make_integer_literal(index));
                type_inst   := make_type_inst(type_index);
                
                declaration := make_declaration(arg.name.name, type_inst);
                block.statements[index] = declaration;
            }
            
            code_struct := New(Code_Struct);
            link_struct_body(code_struct, block);
            
            make_constant_declaration("Captures", code_struct);
        };
        
        captures_struct_inst := make_declaration("__captures__", "Captures", flags = .IS_UNINITIALIZED);
        
        captures_struct_init := ifx 1 {
            captures_ident := make_ident("__captures__");
            
            block := make_empty_block(capture_args.count);
            for arg, index: capture_args {
                assignment := make_binary_operator(#char "=",
                    left  = make_binary_operator(#char ".", captures_ident, arg.name),
                    right = arg.expression,
                );
                block.statements[index] = assignment;
            }
            block;
        };
        
        return_block_code := #code {
            closure: R;
            closure.data = alloc(size_of(Closure_Metadata) + size_of(Captures));
            return closure;
        };
        return_block := compiler_get_nodes(return_block_code);
        
        block := make_block([
            capture_types_decl, 
            captures_struct_decl, 
            captures_struct_inst, 
            captures_struct_init,
        ]);
        
        print_code(block);
        
        return compiler_get_code(block);
    }
    
    result: R;
    return result;
}

process_capture_literal :: (captures: Code) -> bool, [] Code_Argument #compile_time {
    capture_literal := compiler_get_nodes(captures).(*Code_Literal);
    if capture_literal.kind != .LITERAL {
        compiler_report("Parameter 'captures' must be an array or struct literal.", loc = get_location(capture_literal));
        return false, [];
    }
    
    capture_expressions: [] *Code_Node;
    if capture_literal.value_type == {
      case .STRUCT;
        literal_info := capture_literal.struct_literal_info;
        if literal_info.type_expression != null {
            compiler_report("Capture struct literal should not be explicitly typed.", loc = get_location(capture_literal));
            return false, [];
        }
        capture_expressions = literal_info.arguments;
        
      case .ARRAY;
        literal_info := capture_literal.array_literal_info;
        if !(literal_info.array_literal_flags & .WAS_UNTYPED) {
            compiler_report("Capture array literal should not be explicitly typed.", loc = get_location(capture_literal));
            return false, [];
        }
        capture_expressions = literal_info.array_members;
        
      case;
        compiler_report("Parameter 'captures' must be an array or struct literal.", loc = get_location(capture_literal));
        return false, [];
    }
    
    // The same logic is used to process the capture expressions, whether an array or struct literal was provided.
    capture_args := NewArray(capture_expressions.count, Code_Argument);
    for capture_expression, index: capture_expressions {
        arg := *capture_args[index];
        error_expression: *Code_Node;
        
        if capture_expression.kind == {
          case;
            error_expression = capture_expression;
            
          case .IDENT;
            arg.name       = xx capture_expression;
            arg.expression = arg.name;
            
          case .UNARY_OPERATOR;
            unary_op := capture_expression.(*Code_Unary_Operator);
            if unary_op.subexpression.kind == .IDENT && unary_op.operator_type == #char "*" {
                arg.name       = xx unary_op.subexpression;
                arg.expression = unary_op;
            } else {
                error_expression = unary_op;
            }
            
          case .BINARY_OPERATOR;
            binary_op := capture_expression.(*Code_Binary_Operator);
            if binary_op.operator_type == #char "=" {
                assert(binary_op.left.kind == .IDENT);
                arg.name       = xx binary_op.left;
                arg.expression = binary_op.right;
            }
        }
        
        if error_expression {
            compiler_report("Invalid capture expression: must be an identifier or pointer to identifier.", loc = get_location(error_expression));
            return false, [];
        }
        assert(arg.expression != null);
    }
    
    // Verify that there are no name conflicts in the provided captures.
    for arg, index: capture_args {
        for other_index: 0..index-1 {
            other := capture_args[other_index];
            if arg.name.name == other.name.name {
                error_message := tprint("Name conflict in parallel_for captures: '%'", arg.name);
                compiler_report(error_message, loc = get_location(arg.name));
            }
        }
    }
    
    return true, capture_args;
}
