
// // Using a polymorphic struct here to hopefully reduce code bloat since the compiler should deduplicate based on procedure type.
// // Otherwise we would re-generate the Closure struct every time we create a new closure.
// // This also allows other polymorphic procedures to accept a Closure rather than a $T.
// // Closure :: struct(PROCEDURE_TYPE: Type) {
// //     proc:   PROCEDURE_TYPE; // pointer to procedure
// //     data:   *void;          // pointer to generated capture struct
// // }

// Closure :: struct {
//     proc:   *void; // pointer to procedure
//     data:   *void; // pointer to generated capture struct
// }

// /*
//     closure_data :: struct {
//         vtable: struct {
//             init_captures: (*void);
//             override_capture: (name: string, data: *void);
//         },
        
//         captures: struct {
//             // ...
//         }
//     }
    
//     closure := make_closure({ foo = *foo }, (i: int) -> int, #code {
//         foo.* += i;
//         log("foo is %", foo.*);
//     });
// */

// make_closure :: ($signature: Code, $captures: Code, $body: Code) -> Closure #expand {
//     #insert,scope(body) -> Code {
//         push_allocator(temp);
//         auto_release_temp();
        
//         signature_header := compiler_get_nodes(signature).(*Code_Procedure_Header);
//         assert(signature_header.kind == .PROCEDURE_HEADER);
        
//         procedure_decl := New(Code_Declaration);
//         {
//             header := New(Code_Procedure_Header);
//             body   := New(Code_Procedure_Body);
//             block  := New(Code_Block);
            
//             header.body_or_null = body;
//             body.header = header;
//             body.block = block;
            
//             procedure_decl.name = "PROCEDURE";
//             procedure_decl.expression = header;
//             procedure_decl.flags |= .IS_CONSTANT;
            
//             header.arguments = NewArray(signature_header.arguments.count + 1, *Code_Declaration);
//             header.arguments[0] = New(Code_Declaration);
//             header.arguments[0].name = "closure";
//             header.arguments[0].type_inst = make_type_inst_pointer_to(make_type_inst_from_ident("Closure"));
            
//             for signature_header.arguments {
//                 header.arguments[it_index+1] = it;
//             }
            
//             header.returns = signature_header.returns;
            
//             block.statements = NewArray(2, Code_Node);
            
//             // R1, R2, ... := closure.proc(A1, A2, ...);
//             block.statements[0] = ifx 1 {
//                 decl := New(Code_Compound_Declaration);
//                 decl.comma_separated_assignment = New(Code_Comma_Separated_Arguments);
//                 decl.comma_separated_assignment.arguments = NewArray(header.returns.count, Code_Comma_Separated_Argument);
//                 for header.returns {
//                     decl.comma_separated_assignment.arguments[it_index] = make_ident(tprint("R%", it_index));
//                 }
                
//                 call_arguments: NewArray(header.arguments.count, Code_Argument);
//                 call_arguments[0] = make_ident("closure");
//                 for header.arguments {
//                     call_arguments[it_index+1].expression = make_ident(it.name);
//                 }
                
//                 decl.declaration_properties = New(Code_Declaration);
//                 decl.declaration_properties.expression = make_procedure_call(
//                     make_dot_dereference(make_ident("closure"), "proc"),
//                     ..call_arguments,
//                 );
                
//                 decl;
//             }
            
//             // return R1, R2, ...;
//             block.statements[1] = ifx 1 {
//                 return_statement := New(Code_Return);
//                 return_statement.arguments_unsorted = NewArray(header.returns.count, Code_Argument);
//                 for header.returns {
//                     return_statement.arguments_unsorted[it_index] = make_ident(tprint("R%", it_index));
//                 }
                
//                 return_statement;
//             }
//         }
        
        
//         // init_capture_decl := New(Code_Declaration);
//         // {
//         //     header := New(Code_Procedure_Header);
//         //     body   := New(Code_Procedure_Body);
//         //     block  := New(Code_Block);
            
//         //     header.body_or_null = body;
//         //     body.header = header;
//         //     body.block = block;
            
//         //     init_capture_decl.name = "init_capture";
//         //     init_capture_decl.expression = header;
//         //     init_capture_decl.flags |= .IS_CONSTANT;
            
            
            
//         // }
        
        
//         result := compiler_get_nodes(#code using struct #type_info_none { });
//         result.(*Code_Using).expression.(*Code_Struct).block.statements[0] = make_block(procedure_decl);
        
//         // Uncomment this to see what the generated code looks like before it is inserted.
//         sb: String_Builder;
//         print_expression(*sb, result);
//         write_string("----------------------------\n");
//         write_string(builder_to_string(*sb));
//         write_string("\n");
        
//         return compiler_get_code(result);
//     };
    
//     closure: Closure(type_of(PROCEDURE));
//     closure.init_capture(*closure);
//     return closure;
// }



// /*

// #import "Utils";
// main :: () {
//     sum: int;
    
//     closure := make_closure({ sum = *sum }, #code (i: int) -> (int), #code {
//         sum.* += i;
//         log("foo is %", sum.*);
//     });
    
    
//     closure.call(closure);
// }

// */


// The only restriction on closure procedures is that the first parameter needs to be a polymorphic type,
// as this will be used to define the capture struct.
// closure_proc :: (captures: $Captures, ...) -> ... { ... }

// We then need to use code_of in order to get the procedure code, since this is the only way to ensure that we will actually get the procedure body inside of make_closure.
// make_closure(code_of(Closure_Proc), [captures]);



/*
    Taking a new approach. Because of the issue with getting bodiless procedures when calling compiler_get_code,
    we have to use code_of as a workaround. At a minimum, this means declaring any closure procedure separately before we call make_closure to actually turn it into a usable closure.
    
    
    After I get soemthing basic working that allows capture from the scope that creates the closure,
    I am also interested in implementing something like Closure macros that also capture from the caller's scope.
    I have no idea if that would actually be useful (probably not), but it would be interesting!
    
    NOTE:
    I didn't really explain this well earlier while talking to Valigo about or_return, and I thikn I kinda blanked on why I thought this might work,
    but basically I posed this idea of using a macro which returns another generated macro with return,macro_constant to essentially create a single macro take two argument lists.
    
    This would potentially enable macros with variadic numbers of return values because the first macro can generate a new 
    wait no
    im dumb
    ok but what if
    the first macro call generates a polymorphic struct which defines its own macro internally.
    we then call this second macro, which can have a unique type signature.
    
    Or maybe we can just use #modify on the first macro to create a return type which is another macro with the number of return values we actually want to return.
    !!!
    
    
    
*/

Any_Closure :: struct {
    type: *Type_Info;
    call: *void;
    proc: *void;
    data: *void;
}

// TODO: I want to be very careful about how we parameterize this struct so that closures with the same underlying procedure type are considered the same closure Type, regardless of the captures.
//       If we want to carry around additional type info about the captures, we should embed that info into the capture struct as a sort of common header, so that its accesible at runtime only if needed. 

Closure :: struct(Call_Type: Type) {
    proc: *void;
    data: *void;
    
    call :: Call_Type;
}






// NOTE: perhaps we should put the Type info for every captures struct inside the captures struct allocation, so that Closure.call can do a basic typecheck for safety and to make sure the captures struct was not overwritten or whatever. 

main :: () {
    main_local := 5;
    
    closure_proc :: (using captures: $Captures, parameter: int) -> int {
        return parameter + main_local;
    }
    
    my_closure := make_closure(code_of(closure_proc), [ main_local ]);
    
    result := my_closure(3);
    
    log("result is %", result);
}


make_closure :: () {
    /*
        How to simplify the capture struct generation?
        
        If we want to support the use of more complex expressions within struct literals,
        then we really cant avoid doing the code gen for this as code nodes.
        But perhaps we can remove the need to make the separate CAPTURE_TYPES array by using a Scope instance and dereferencing that directly.
    */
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
