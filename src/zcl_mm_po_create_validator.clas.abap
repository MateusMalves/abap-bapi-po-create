*&---------------------------------------------------------------------*
*& Class ZCL_MM_PO_CREATE_VALIDATOR
*&---------------------------------------------------------------------*
*& Pure validation of a purchase-order creation request, before
*& any BAPI is called. The BAPI will validate again against
*& customizing and master data - that is its job - but catching
*& a structurally impossible request here means the caller gets
*& every problem in one list, in domain words, without burning
*& a test-run round trip per mistake. Same layering as request
*& validation in front of a Python service: cheap, local,
*& complete; the database still has the final word.
*&
*& Errors are data (a table), not exceptions: whoever typed the
*& order fixes all of them in one pass.
*&---------------------------------------------------------------------*
CLASS zcl_mm_po_create_validator DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES: BEGIN OF ty_item,
             material      TYPE string,
             plant         TYPE string,
             quantity      TYPE p LENGTH 8 DECIMALS 3,
             unit          TYPE string,
             net_price     TYPE p LENGTH 8 DECIMALS 2,
             price_unit    TYPE i,
             delivery_date TYPE d,
           END OF ty_item.
    TYPES ty_items TYPE STANDARD TABLE OF ty_item
          WITH DEFAULT KEY.

    TYPES: BEGIN OF ty_request,
             doc_type  TYPE string,
             vendor    TYPE string,
             purch_org TYPE string,
             pur_group TYPE string,
             comp_code TYPE string,
             currency  TYPE string,
             doc_date  TYPE d,
             items     TYPE ty_items,
           END OF ty_request.

    TYPES: BEGIN OF ty_error,
             field   TYPE string,
             code    TYPE string,
             message TYPE string,
           END OF ty_error.
    TYPES ty_errors TYPE STANDARD TABLE OF ty_error
          WITH DEFAULT KEY.

    METHODS validate
      IMPORTING
        is_request      TYPE ty_request
      RETURNING
        VALUE(rt_errors) TYPE ty_errors.

  PRIVATE SECTION.
    METHODS require
      IMPORTING
        iv_value  TYPE string
        iv_field  TYPE string
      CHANGING
        ct_errors TYPE ty_errors.

ENDCLASS.


CLASS zcl_mm_po_create_validator IMPLEMENTATION.

  METHOD validate.
    require( EXPORTING iv_value = is_request-doc_type
                       iv_field = 'DOC_TYPE'
             CHANGING  ct_errors = rt_errors ).
    require( EXPORTING iv_value = is_request-vendor
                       iv_field = 'VENDOR'
             CHANGING  ct_errors = rt_errors ).
    require( EXPORTING iv_value = is_request-purch_org
                       iv_field = 'PURCH_ORG'
             CHANGING  ct_errors = rt_errors ).
    require( EXPORTING iv_value = is_request-pur_group
                       iv_field = 'PUR_GROUP'
             CHANGING  ct_errors = rt_errors ).
    require( EXPORTING iv_value = is_request-comp_code
                       iv_field = 'COMP_CODE'
             CHANGING  ct_errors = rt_errors ).
    require( EXPORTING iv_value = is_request-currency
                       iv_field = 'CURRENCY'
             CHANGING  ct_errors = rt_errors ).

    IF is_request-doc_date IS INITIAL.
      APPEND VALUE #( field = 'DOC_DATE' code = 'REQUIRED'
                      message = 'Document date is required' )
        TO rt_errors.
    ENDIF.

    IF is_request-items IS INITIAL.
      APPEND VALUE #( field = 'ITEMS' code = 'EMPTY'
                      message = 'A purchase order needs at least'
                             && ' one item' )
        TO rt_errors.
      RETURN.
    ENDIF.

    LOOP AT is_request-items INTO DATA(ls_item).
      DATA(lv_pos) = sy-tabix.
      DATA(lv_prefix) = |ITEMS[{ lv_pos }]|.

      IF ls_item-material IS INITIAL.
        APPEND VALUE #( field = |{ lv_prefix }-MATERIAL|
                        code = 'REQUIRED'
                        message = 'Material is required' )
          TO rt_errors.
      ENDIF.
      IF ls_item-plant IS INITIAL.
        APPEND VALUE #( field = |{ lv_prefix }-PLANT|
                        code = 'REQUIRED'
                        message = 'Plant is required' )
          TO rt_errors.
      ENDIF.
      IF ls_item-quantity <= 0.
        APPEND VALUE #( field = |{ lv_prefix }-QUANTITY|
                        code = 'NOT_POSITIVE'
                        message = 'Quantity must be greater'
                               && ' than zero' )
          TO rt_errors.
      ENDIF.
      " A standard PO item with zero or negative price is either
      " a free-goods case (different item category, out of scope
      " here) or a typing mistake. Refuse it loudly instead of
      " letting a zero-price order reach the BAPI.
      IF ls_item-net_price <= 0.
        APPEND VALUE #( field = |{ lv_prefix }-NET_PRICE|
                        code = 'NOT_POSITIVE'
                        message = 'Net price must be greater'
                               && ' than zero' )
          TO rt_errors.
      ENDIF.
      IF ls_item-price_unit <= 0.
        APPEND VALUE #( field = |{ lv_prefix }-PRICE_UNIT|
                        code = 'NOT_POSITIVE'
                        message = 'Price unit must be greater'
                               && ' than zero' )
          TO rt_errors.
      ENDIF.
      IF ls_item-delivery_date IS INITIAL.
        APPEND VALUE #( field = |{ lv_prefix }-DELIVERY_DATE|
                        code = 'REQUIRED'
                        message = 'Delivery date is required' )
          TO rt_errors.
      ELSEIF is_request-doc_date IS NOT INITIAL
         AND ls_item-delivery_date < is_request-doc_date.
        APPEND VALUE #( field = |{ lv_prefix }-DELIVERY_DATE|
                        code = 'BEFORE_DOC_DATE'
                        message = 'Delivery date is before the'
                               && ' document date' )
          TO rt_errors.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD require.
    IF iv_value IS INITIAL.
      APPEND VALUE #( field = iv_field code = 'REQUIRED'
                      message = |{ iv_field } is required| )
        TO ct_errors.
    ENDIF.
  ENDMETHOD.

ENDCLASS.
