"""gdb command naming the GTK widget a log message is about."""

import gdb


def innermost_widget() -> int | None:
    frame = gdb.newest_frame()
    while frame is not None:
        try:
            return int(frame.read_var('widget'))
        except ValueError, RuntimeError, gdb.error:
            frame = frame.older()
    return None


def call(expression: str) -> gdb.Value:
    return gdb.parse_and_eval(expression)


def describe(address: int) -> str:
    type_name = call(f'(char *) g_type_name_from_instance((GTypeInstance *) {address})').string()
    name = call(f'(char *) gtk_widget_get_name((GtkWidget *) {address})').string()
    return f'{type_name} "{name}"'


def related(address: int, relation: str) -> int:
    return int(call(f'(long) gtk_widget_get_{relation}((GtkWidget *) {address})'))


class WidgetChain(gdb.Command):
    """Print the innermost `widget` on the stack with its direct children, then each ancestor."""

    def __init__(self) -> None:
        super().__init__('widget-chain', gdb.COMMAND_USER)

    def invoke(self, argument: str, from_tty: bool) -> None:
        address = innermost_widget()
        if not address:
            return
        gdb.write(f'  {describe(address)}\n')
        child = related(address, 'first_child')
        while child:
            gdb.write(f'      child: {describe(child)}\n')
            child = related(child, 'next_sibling')
        address = related(address, 'parent')
        while address:
            gdb.write(f'  {describe(address)}\n')
            address = related(address, 'parent')


WidgetChain()
