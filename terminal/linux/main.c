#define _DEFAULT_SOURCE
#include <gtk/gtk.h>
#include <vte/vte.h>
#include <gdk/gdkkeysyms.h>
#include <unistd.h>
#include <signal.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <libgen.h>
#include <sys/types.h>

typedef struct {
    GtkWidget *window;
    VteTerminal *terminal;
    GPid child;
    int font_size, stage;
    gboolean test, closing;
    guint timer;
    gint64 deadline;
    gchar *geometry, *executable;
} App;
static void font(App *app) {
    PangoFontDescription *description=pango_font_description_new();
    pango_font_description_set_family(description,"Monospace");
    pango_font_description_set_size(description,app->font_size*PANGO_SCALE);
    vte_terminal_set_font(app->terminal,description);pango_font_description_free(description);
}
static void copy_text(GtkWidget *widget,gpointer value) {(void)widget;vte_terminal_copy_clipboard_format(((App *)value)->terminal,VTE_FORMAT_TEXT);}
static void paste_text(GtkWidget *widget,gpointer value) {(void)widget;vte_terminal_paste_clipboard(((App *)value)->terminal);}
static void bigger(GtkWidget *widget,gpointer value) {(void)widget;App *app=value;if(app->font_size<36)app->font_size++;font(app);}
static void smaller(GtkWidget *widget,gpointer value) {(void)widget;App *app=value;if(app->font_size>10)app->font_size--;font(app);}
static void actual(GtkWidget *widget,gpointer value) {(void)widget;App *app=value;app->font_size=16;font(app);}
static void new_window(GtkWidget *widget,gpointer value) {
    (void)widget;App *app=value;gchar *args[]={app->executable,NULL};GError *error=NULL;
    if(!g_spawn_async(NULL,args,NULL,G_SPAWN_DEFAULT,NULL,NULL,NULL,&error)){g_printerr("CCLSH: %s\n",error->message);g_clear_error(&error);}
}
static void close_window(GtkWidget *widget,gpointer value) {(void)widget;gtk_window_close(GTK_WINDOW(((App *)value)->window));}
static gboolean confirm_close(GtkWidget *window,GdkEvent *event,gpointer value) {
    (void)event;App *app=value;
    VtePty *pty=vte_terminal_get_pty(app->terminal);
    pid_t foreground=pty?tcgetpgrp(vte_pty_get_fd(pty)):-1;
    if(!app->test && app->child>0 && foreground>0 && foreground!=app->child) {
        GtkWidget *dialog=gtk_message_dialog_new(GTK_WINDOW(window),GTK_DIALOG_MODAL,GTK_MESSAGE_QUESTION,GTK_BUTTONS_NONE,"Close this terminal?");
        gtk_message_dialog_format_secondary_text(GTK_MESSAGE_DIALOG(dialog),"A command is still running in this window.");
        gtk_dialog_add_buttons(GTK_DIALOG(dialog),"Cancel",GTK_RESPONSE_CANCEL,"Close",GTK_RESPONSE_ACCEPT,NULL);
        int response=gtk_dialog_run(GTK_DIALOG(dialog));gtk_widget_destroy(dialog);
        return response!=GTK_RESPONSE_ACCEPT;
    }
    return FALSE;
}
static void destroyed(GtkWidget *widget,gpointer value) {
    (void)widget;App *app=value; app->closing=TRUE;
    if(app->timer){g_source_remove(app->timer);app->timer=0;}
    if(app->child>0)kill(app->child,SIGHUP);
    gtk_main_quit();
}
static void child_exited(VteTerminal *terminal,gint status,gpointer value) {
    (void)terminal;App *app=value;app->child=0;
    if(app->closing)return;
    if(app->test){g_printerr("FAIL independent app: shell exited early (%d)\n",status);exit(1);}
    gtk_widget_destroy(app->window);
}
static void type_text(App *app,const char *text){vte_terminal_feed_child(app->terminal,text,-1);}
static gboolean has_line(const gchar *text,const gchar *target) {
    gchar **lines=g_strsplit(text,"\n",-1);gboolean found=FALSE;
    for(gsize i=0;lines[i];i++)if(!strcmp(g_strstrip(lines[i]),target)){found=TRUE;break;}
    g_strfreev(lines);return found;
}
static gboolean interrupt_child(gpointer value){App *app=value;type_text(app,"\003(+ 987000 654)\r");return G_SOURCE_REMOVE;}
static gboolean test_tick(gpointer value) {
    App *app=value;
    if(g_get_monotonic_time()>app->deadline){g_printerr("FAIL independent app at stage %d\n",app->stage);exit(1);}
    gchar *text=vte_terminal_get_text_format(app->terminal,VTE_FORMAT_TEXT);
    if(!text)return G_SOURCE_CONTINUE;
    switch(app->stage) {
    case 0:if(strstr(text,"(CCLSH-USER)")&&strstr(text,"$")){app->stage=1;type_text(app,"(+ 123000 456)\r");}break;
    case 1:if(has_line(text,"123456")) {
        if(!strstr(text,"(+ 123000 456)\n123456")){g_printerr("FAIL: answer did not stay below command\n");exit(1);}
        app->stage=2;type_text(app,"echo \"ação β 医 😀\"\r");
    }break;
    case 2:if(has_line(text,"ação β 医 😀")){app->stage=3;type_text(app,"sleep 30\r");g_timeout_add(700,interrupt_child,app);}break;
    case 3:if(has_line(text,"987654")){app->stage=4;gtk_window_resize(GTK_WINDOW(app->window),800,500);}break;
    case 4:{
        app->stage=5;
        app->geometry=g_strdup_printf("GUI_GEOMETRY=%ldx%ld",vte_terminal_get_row_count(app->terminal),vte_terminal_get_column_count(app->terminal));
        type_text(app,"(multiple-value-bind (r c) (cclsh::terminal-size) (format t \"GUI_GEOMETRY=~Dx~D~%\" r c) (values))\r");
    }break;
    case 5:if(has_line(text,app->geometry)) {
        g_print("PASS independent app: rendered command/answer order, Unicode, Ctrl-C, resize and PTY geometry\n");
        app->stage=6;app->timer=0;app->closing=TRUE;gtk_widget_destroy(app->window);g_free(text);return G_SOURCE_REMOVE;
    }break;
    default:break;
    }
    g_free(text);return G_SOURCE_CONTINUE;
}
static void spawned(VteTerminal *terminal,GPid pid,GError *error,gpointer value) {
    (void)terminal;App *app=value;
    if(error){g_printerr("CCLSH could not start: %s\n",error->message);exit(1);}
    app->child=pid;
    if(app->test){app->deadline=g_get_monotonic_time()+30*G_USEC_PER_SEC;app->timer=g_timeout_add(200,test_tick,app);}
}
static void item(GtkWidget *menu,GtkAccelGroup *accelerators,const char *label,guint key,GdkModifierType modifiers,GCallback action,App *app) {
    GtkWidget *entry=gtk_menu_item_new_with_label(label);gtk_menu_shell_append(GTK_MENU_SHELL(menu),entry);
    g_signal_connect(entry,"activate",action,app);
    gtk_widget_add_accelerator(entry,"activate",accelerators,key,modifiers,GTK_ACCEL_VISIBLE);
}
int main(int argc,char **argv) {
    App app={0};app.font_size=16;
    for(int i=1;i<argc;i++)if(!strcmp(argv[i],"--self-test"))app.test=TRUE;
    g_set_prgname("org.femtoemacs.cclsh"); g_set_application_name("CCLSH"); gtk_init(NULL,NULL);
    char executable[PATH_MAX];ssize_t length=readlink("/proc/self/exe",executable,sizeof(executable)-1);
    if(length<0){perror("/proc/self/exe");return 1;}executable[length]=0;app.executable=g_strdup(executable);
    gchar *directory=g_path_get_dirname(executable),*shell=g_build_filename(directory,"cclsh",NULL);
    app.window=gtk_window_new(GTK_WINDOW_TOPLEVEL);gtk_window_set_title(GTK_WINDOW(app.window),"CCLSH");
    gtk_window_set_default_size(GTK_WINDOW(app.window),1060,700);gtk_window_set_icon_name(GTK_WINDOW(app.window),"org.femtoemacs.cclsh");
    GtkWidget *box=gtk_box_new(GTK_ORIENTATION_VERTICAL,0),*bar=gtk_menu_bar_new(),*root=gtk_menu_item_new_with_label("Terminal"),*menu=gtk_menu_new();
    gtk_menu_item_set_submenu(GTK_MENU_ITEM(root),menu);gtk_menu_shell_append(GTK_MENU_SHELL(bar),root);
    GtkAccelGroup *accelerators=gtk_accel_group_new();gtk_window_add_accel_group(GTK_WINDOW(app.window),accelerators);
    item(menu,accelerators,"New Window",GDK_KEY_n,GDK_CONTROL_MASK|GDK_SHIFT_MASK,G_CALLBACK(new_window),&app);
    item(menu,accelerators,"Copy",GDK_KEY_c,GDK_CONTROL_MASK|GDK_SHIFT_MASK,G_CALLBACK(copy_text),&app);
    item(menu,accelerators,"Paste",GDK_KEY_v,GDK_CONTROL_MASK|GDK_SHIFT_MASK,G_CALLBACK(paste_text),&app);
    item(menu,accelerators,"Larger Text",GDK_KEY_plus,GDK_CONTROL_MASK,G_CALLBACK(bigger),&app);
    item(menu,accelerators,"Smaller Text",GDK_KEY_minus,GDK_CONTROL_MASK,G_CALLBACK(smaller),&app);
    item(menu,accelerators,"Actual Size",GDK_KEY_0,GDK_CONTROL_MASK,G_CALLBACK(actual),&app);
    item(menu,accelerators,"Close Window",GDK_KEY_w,GDK_CONTROL_MASK|GDK_SHIFT_MASK,G_CALLBACK(close_window),&app);
    gtk_container_add(GTK_CONTAINER(app.window),box);gtk_box_pack_start(GTK_BOX(box),bar,FALSE,FALSE,0);
    app.terminal=VTE_TERMINAL(vte_terminal_new());
    GdkRGBA background,foreground;gdk_rgba_parse(&background,"#fafafa");gdk_rgba_parse(&foreground,"#202124");
    vte_terminal_set_colors(app.terminal,&foreground,&background,NULL,0);
    vte_terminal_set_scrollback_lines(app.terminal,10000);vte_terminal_set_cursor_blink_mode(app.terminal,VTE_CURSOR_BLINK_OFF);font(&app);
    GtkWidget *scroll=gtk_scrolled_window_new(NULL,NULL);gtk_container_add(GTK_CONTAINER(scroll),GTK_WIDGET(app.terminal));
    gtk_widget_set_margin_start(GTK_WIDGET(app.terminal),10);gtk_widget_set_margin_end(GTK_WIDGET(app.terminal),10);
    gtk_widget_set_margin_top(GTK_WIDGET(app.terminal),10);gtk_widget_set_margin_bottom(GTK_WIDGET(app.terminal),10);
    gtk_box_pack_start(GTK_BOX(box),scroll,TRUE,TRUE,0);
    g_signal_connect(app.window,"delete-event",G_CALLBACK(confirm_close),&app);g_signal_connect(app.window,"destroy",G_CALLBACK(destroyed),&app);
    g_signal_connect(app.terminal,"child-exited",G_CALLBACK(child_exited),&app);
    gtk_widget_show_all(app.window);gtk_widget_grab_focus(GTK_WIDGET(app.terminal));
    gchar **environment=g_get_environ();environment=g_environ_setenv(environment,"TERM","xterm-256color",TRUE);
    environment=g_environ_setenv(environment,"COLORTERM","truecolor",TRUE);environment=g_environ_setenv(environment,"TERM_PROGRAM","CCLSH",TRUE);
    environment=g_environ_setenv(environment,"SHELL",shell,TRUE);
    gchar *arguments[]={shell,NULL};
    vte_terminal_spawn_async(app.terminal,VTE_PTY_DEFAULT,g_get_home_dir(),arguments,environment,G_SPAWN_DEFAULT,NULL,NULL,NULL,-1,NULL,spawned,&app);
    g_strfreev(environment);gtk_main();g_free(shell);g_free(directory);g_free(app.geometry);g_free(app.executable);return 0;
}
