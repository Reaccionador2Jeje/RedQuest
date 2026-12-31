#include <jni.h>
#include <stdlib.h>
#include <mruby.h>
#include <mruby/compile.h>
#include <mruby/array.h>
#include <mruby/string.h>
#include <mruby/numeric.h>

static mrb_state *vm;
static mrb_value session;
static int fail(JNIEnv *env) {
    if (!vm || !vm->exc) return 0;
    mrb_value e=mrb_obj_value(vm->exc);
    vm->exc=NULL;
    mrb_value s=mrb_inspect(vm,e);
    jclass type=(*env)->FindClass(env,"java/lang/IllegalStateException");
    (*env)->ThrowNew(env,type,RSTRING_PTR(s));
    return 1;
}
static void script(JNIEnv *env,jstring source) {
    const char *p=(*env)->GetStringUTFChars(env,source,NULL);
    if (!p) return;
    mrb_load_string(vm,p);
    (*env)->ReleaseStringUTFChars(env,source,p);
}
JNIEXPORT void JNICALL Java_dev_atdev_redquest_QuestNative_init(JNIEnv *env,jclass c,jstring source,jstring save) {
    if(vm) { mrb_close(vm); vm=NULL; }
    vm=mrb_open();
    if(!vm) { (*env)->ThrowNew(env,(*env)->FindClass(env,"java/lang/OutOfMemoryError"),"mruby"); return; }
    script(env,source);
    if(fail(env)) return;
    int arena=mrb_gc_arena_save(vm);
    mrb_value cls=mrb_obj_value(mrb_class_get(vm,"QuestSession"));
    const char *s=(*env)->GetStringUTFChars(env,save,NULL);
    if(!s) return;
    if(*s) {
        mrb_value data=mrb_str_new_cstr(vm,s);
        session=mrb_funcall(vm,cls,"load",1,data);
        if(vm->exc) { vm->exc=NULL; session=mrb_funcall(vm,cls,"new",0); }
    } else session=mrb_funcall(vm,cls,"new",0);
    (*env)->ReleaseStringUTFChars(env,save,s);
    if(!fail(env)) mrb_gc_register(vm,session);
    mrb_gc_arena_restore(vm,arena);
}
JNIEXPORT void JNICALL Java_dev_atdev_redquest_QuestNative_tick(JNIEnv *env,jclass c,jfloat t,jfloat f,jfloat s,jfloat x,jfloat y) {
    int a=mrb_gc_arena_save(vm);
    mrb_funcall(vm,session,"update",5,mrb_float_value(vm,t),mrb_float_value(vm,f),mrb_float_value(vm,s),mrb_float_value(vm,x),mrb_float_value(vm,y));
    fail(env); mrb_gc_arena_restore(vm,a);
}
JNIEXPORT void JNICALL Java_dev_atdev_redquest_QuestNative_action(JNIEnv *env,jclass c,jstring key) {
    int a=mrb_gc_arena_save(vm);
    const char *p=(*env)->GetStringUTFChars(env,key,NULL);
    if(!p) return;
    mrb_funcall(vm,session,"action",1,mrb_str_new_cstr(vm,p));
    (*env)->ReleaseStringUTFChars(env,key,p);
    fail(env); mrb_gc_arena_restore(vm,a);
}
static jfloatArray array(JNIEnv *env,const char *name,int chunk) {
    int a=mrb_gc_arena_save(vm);
    mrb_value v=chunk<0 ? mrb_funcall(vm,session,name,0) : mrb_funcall(vm,session,name,1,mrb_int_value(vm,chunk));
    if(fail(env)) { mrb_gc_arena_restore(vm,a); return NULL; }
    mrb_int n=RARRAY_LEN(v);
    jfloatArray result=(*env)->NewFloatArray(env,n);
    if(result) {
        jfloat buf[1024];
        for(mrb_int offset=0;offset<n;offset+=1024) {
            mrb_int count=n-offset<1024?n-offset:1024;
            for(int i=0;i<count;i++) {
                mrb_value item=mrb_ary_ref(vm,v,offset+i);
                buf[i]=mrb_integer_p(item)?(float)mrb_integer(item):(float)mrb_float(item);
            }
            (*env)->SetFloatArrayRegion(env,result,offset,count,buf);
        }
    }
    mrb_gc_arena_restore(vm,a);
    return result;
}
JNIEXPORT jfloatArray JNICALL Java_dev_atdev_redquest_QuestNative_topMesh(JNIEnv *e,jclass c,jint i) {return array(e,"top_mesh",i);}
JNIEXPORT jfloatArray JNICALL Java_dev_atdev_redquest_QuestNative_topActors(JNIEnv *e,jclass c) {return array(e,"top_actors",-1);}
JNIEXPORT jfloatArray JNICALL Java_dev_atdev_redquest_QuestNative_frame(JNIEnv *e,jclass c) {return array(e,"frame",-1);}
JNIEXPORT jfloatArray JNICALL Java_dev_atdev_redquest_QuestNative_mesh(JNIEnv *e,jclass c,jint i) {return array(e,"mesh",i);}
JNIEXPORT jfloatArray JNICALL Java_dev_atdev_redquest_QuestNative_dirty(JNIEnv *e,jclass c) {return array(e,"dirty",-1);}
JNIEXPORT jfloatArray JNICALL Java_dev_atdev_redquest_QuestNative_actors(JNIEnv *e,jclass c) {return array(e,"actors",-1);}
static jstring string(JNIEnv *env,const char *method) {
    int a=mrb_gc_arena_save(vm);
    mrb_value v=mrb_funcall(vm,session,method,0);
    jstring result=fail(env)?NULL:(*env)->NewStringUTF(env,RSTRING_PTR(v));
    mrb_gc_arena_restore(vm,a);
    return result;
}
JNIEXPORT jstring JNICALL Java_dev_atdev_redquest_QuestNative_save(JNIEnv *e,jclass c) {return string(e,"dump");}
JNIEXPORT jstring JNICALL Java_dev_atdev_redquest_QuestNative_status(JNIEnv *e,jclass c) {return string(e,"status");}

JNIEXPORT void JNICALL Java_dev_atdev_redquest_QuestNative_online(JNIEnv *env,jclass c,jstring state,jstring terrain,jstring edits,jstring status) {
    int a=mrb_gc_arena_save(vm);
    jstring inputs[]={state,terrain,edits,status};
    mrb_value args[4];
    for(int i=0;i<4;i++){
        const char *p=(*env)->GetStringUTFChars(env,inputs[i],NULL);
        if(!p){mrb_gc_arena_restore(vm,a);return;}
        args[i]=mrb_str_new_cstr(vm,p);(*env)->ReleaseStringUTFChars(env,inputs[i],p);
    }
    mrb_funcall_argv(vm,session,mrb_intern_lit(vm,"online_apply"),4,args);
    fail(env);mrb_gc_arena_restore(vm,a);
}
JNIEXPORT void JNICALL Java_dev_atdev_redquest_QuestNative_onlineCamera(JNIEnv *env,jclass c,jfloat dt) {
    int a=mrb_gc_arena_save(vm);
    mrb_funcall(vm,session,"online_camera",1,mrb_float_value(vm,dt));
    fail(env);mrb_gc_arena_restore(vm,a);
}
