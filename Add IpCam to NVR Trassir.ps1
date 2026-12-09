# Запуск таймера
$watch = [System.Diagnostics.Stopwatch]::StartNew()

add-type @"
    using System.Net;
    using System.Security.Cryptography.X509Certificates;
    public class TrustAllCertsPolicy : ICertificatePolicy {
        public bool CheckValidationResult(
            ServicePoint srvPoint, X509Certificate certificate,
            WebRequest request, int certificateProblem) {
            return true;
        }
    }
"@
[System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCertsPolicy

#Указываем тут пароли от регистратора и камер
$NvrPass = $env:TRASSIR_PASS
$CamPass = $env:CAM_PASS


#Адреса регистраторв
#nvr-bat1
$NVR = "10.0.44.2:8080"
$IPL = '10.0.44.'

#Переменная с указанием пути к лог файлу
$logFile = "W:\Skripts\logs\logfiles\logfile_Add_IPCam_to_trassir_$(Get-Date -Format 'dd-MM-yyyy').txt"

# Отправляем запрос и сохраняем его в переменные для последующей работы
try {
    $SIDReg = Invoke-RestMethod -Uri "https://$NVR/login?password=$NvrPass" 
    $sid = $SIDReg.sid
    $success = $SIDReg.success
    Add-Content -Path $logFile -Value "[$(Get-Date)] Получили sid=$sid у регистратора."
}
catch {
    Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при получении SID: $_"
    exit
}

# Массив для хранения IP адресов камер на регистраторе
$allIPCamReg = @()

if ("1" -eq $success) {
    for ($i = 237; $i -le 237; $i++) {
        $IPCam = $IPL + $i
        $testArray = [System.Collections.ArrayList]@{}
        # Массив для хранения IP адресов камер на регистраторе
        #$allIPCamReg = @()
        If ((Test-Connection -Count 3 -ComputerName $IPCam -quiet) -ne $false) {
            Add-Content -Path $logFile -Value "[$(Get-Date)] Камера доступна: $IPCam. Проверяем наличие на регистраторе."

            # Получаем список GUID камер на регистраторе
            try {
                $GUIDReg = Invoke-RestMethod -Uri "https://$NVR/objects/?sid=$sid" 
                $GUIDReg | Where-Object { $_.class -eq "IP Device" } | ForEach-Object { $arrayID = $testArray.Add($_.guid) }
                Add-Content -Path $logFile -Value "[$(Get-Date)] Получены GUID камер на регистраторе."
            }
            catch {
                Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при получении GUID камер: $_"
                continue
            }

            # Подставляем GUID камер и смотрим IP адреса
            foreach ($element in $testArray) {
                # Получаем IP адрес камеры
                $str2 = "https://$NVR/settings/ip_cameras/$element/connection_ip?sid=$sid"
                try {
                    $ResponseReg2 = Invoke-RestMethod -Uri $str2
                    $allIPCamReg += $ResponseReg2.value
                    Add-Content -Path $logFile -Value "[$(Get-Date)] Получен IP адрес для камеры с GUID $element : $($ResponseReg2.value)."
                }
                catch {
                    Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при получении IP адреса для камеры с GUID $element : $_"
                }
            }

            # Сравнение IP камер
            $differences = Compare-Object -ReferenceObject $IPCam -DifferenceObject $allIPCamReg
            # Обработка различий
            foreach ($difference in $differences) {
                if ($difference.SideIndicator -eq '<=') {
                    Add-Content -Path $logFile -Value "[$(Get-Date)] Камеры с адресом $IPCam нет на регистраторе, можем добавлять."
               
                    # Подгружаем библиотеку
                    try {
                        Invoke-RestMethod -Uri "https://$NVR/settings/ip_cameras/ip_camera_add/Dahua/load_dll=1?sid=$sid"
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Библиотека успешно загружена для камеры $IPCam."
                    }
                    catch {
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при загрузке библиотеки для камеры $IPCam : $_"
                    }

                    # Указываем логин камеры
                    try {
                        Invoke-RestMethod -Uri "https://$NVR/settings/ip_cameras/ip_camera_add/Dahua/create_username=admin?sid=$sid"
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Логин камеры установлен: admin для $IPCam."
                    }
                    catch {
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при установке логина для камеры $IPCam : $_"
                    }

                    # Указываем пароль камеры
                    try {
                        Invoke-RestMethod -Uri "https://$NVR/settings/ip_cameras/ip_camera_add/Dahua/create_password=$CamPass?sid=$sid"
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Пароль камеры установлен для $IPCam."
                    }
                    catch {
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при установке пароля для камеры $IPCam : $_"
                    }

                    # Указываем IP адрес камеры 
                    $str = "https://$NVR/settings/ip_cameras/ip_camera_add/Dahua/create_address=" + $IPCam + "?sid=$sid"
                    try {
                        Invoke-RestMethod -Uri $str
                        Add-Content -Path $logFile -Value "[$(Get-Date)] IP адрес камеры установлен: $IPCam."
                    }
                    catch {
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при установке IP адреса для камеры $IPCam : $_"
                    }

                    # Указываем, по какому порту подключать камеру
                    try {
                        Invoke-RestMethod -Uri "https://$NVR/settings/ip_cameras/ip_camera_add/Dahua/create_port=80?sid=$sid"
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Порт 80 установлен для камеры $IPCam."
                    }
                    catch {
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при установке порта для камеры $IPCam : $_"
                    }

                    # Определяем модель камеры
                    try {
                        Invoke-RestMethod -Uri "https://$NVR/settings/ip_cameras/ip_camera_add/Dahua/create_model=autodetect?sid=$sid"
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Модель камеры определена как autodetect для $IPCam."
                    }
                    catch {
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при определении модели для камеры $IPCam : $_"
                    }

                    # Подключаем камеру согласно автодетекции и определения модели
                    try {
                        Invoke-RestMethod -Uri "https://$NVR/settings/ip_cameras/ip_camera_add/Dahua/autodetect_result=Detecting?sid=$sid"
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Камера $IPCam подключена согласно автодетекции."
                    }
                    catch {
                        Add-Content -Path $logFile -Value "[$(Get-Date)] Ошибка при подключении камеры $IPCam : $_"
                    }

                    # Задержка в 30 секунд, чтобы регистратор успевал обрабатывать запросы
                    Start-Sleep -Seconds 40
    
                    #Выводим информацию о том что камера подключена с адресом из перемонной $IPCam
                    $CameraAdd = "Камера $IPCam успешно добавлена в видеорегистратор"
                    Write-Output $CameraAdd
                } 
            }
        }
        else {
            Add-Content -Path $logFile -Value "[$(Get-Date)] Камера недоступна: $IPCam."
        }
    }         
}
        


# Остановка таймера и вывод времени выполнения скрипта
$watch.Stop() 
Write-Host "Время выполнения скрипта $($watch.Elapsed)" 
